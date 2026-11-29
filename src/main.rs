use std::path::PathBuf;
use std::sync::Arc;
use std::time::Duration;

use anyhow::Result;
use tokio::sync::mpsc;
use tracing::{info, warn};
use tracing_subscriber::fmt::writer::{BoxMakeWriter, MakeWriterExt};

use aglibot::bot::{Bot, Event};
use aglibot::bot::ingress::{WorkQueue, recv_work, try_handle_fast_control};
use aglibot::channels::Outlets;
use aglibot::channels::telegram::Telegram;
use aglibot::config::Config;
use aglibot::error_report::{Fault, Reporter, report};
use aglibot::mind::models::Models;
use aglibot::{channels, config_watch, control, evolution, mind, store};

#[tokio::main]
async fn main() -> Result<()> {
    // The runtime root's .env first, so the bot need not run from a source checkout.
    if let Some(root) = std::env::var_os("AGLI_ROOT") {
        dotenvy::from_path(PathBuf::from(root).join(".env")).ok();
    }
    dotenvy::dotenv().ok();
    let mut args = std::env::args_os().skip(1);
    let rehearsal = match args.next() {
        None => false,
        Some(cmd) if cmd == "migrate-bson" => {
            let code = store::migrate::run(args).await?;
            std::process::exit(code);
        }
        Some(cmd) if cmd == "stickers-recaption" => return mind::media::recaption_command(args).await,
        Some(cmd) if cmd == "stickers-web" => anyhow::bail!("use the standalone stickers-web executable"),
        Some(cmd) if cmd == "import-jsonl" => anyhow::bail!("use the legacy release to import JSONL into an isolated MongoDB, then migrate-bson"),
        Some(cmd) if cmd == "rehearse-startup" && args.next().is_none() => true,
        Some(_) => anyhow::bail!("usage: aglibot [migrate-bson | stickers-recaption | rehearse-startup]; run without arguments to start the bot"),
    };
    // start-bot.ps1 sets this so the log shows in the bot's console window and still lands in a file.
    let log_writer = match std::env::var_os("AGLI_LOG_FILE") {
        Some(path) => {
            let file = std::fs::OpenOptions::new().create(true).append(true).open(path)?;
            BoxMakeWriter::new(std::io::stdout.and(Arc::new(file)))
        }
        None => BoxMakeWriter::new(std::io::stdout),
    };
    tracing_subscriber::fmt()
        .with_env_filter(
            tracing_subscriber::EnvFilter::try_from_default_env().unwrap_or_else(|_| "info".into()),
        )
        .with_writer(log_writer)
        .init();

    let root = std::env::var_os("AGLI_ROOT").map(PathBuf::from).unwrap_or(std::env::current_dir()?);
    if rehearsal {
        let cfg = Config::load(&root)?;
        for path in [&cfg.runtime.data_dir, &cfg.runtime.work_dir, &cfg.runtime.mind_dir] {
            anyhow::ensure!(path.components().all(|c| matches!(c, std::path::Component::Normal(_))), "invalid rehearsal directory");
        }
        anyhow::ensure!(cfg.runtime.mongo.database.starts_with("rehearsal_") &&
            std::env::var("AGLI_EXPECT_DATABASE").ok().as_ref() == Some(&cfg.runtime.mongo.database),
            "rehearsal requires a matching rehearsal database");
        return run(Arc::new(cfg), Err(anyhow::anyhow!("offline rehearsal")), true).await;
    }
    let cfg = match Config::load(&root) {
        Ok(cfg) => Arc::new(cfg),
        Err(error) => {
            let reporter = Config::owner_telegram(&root).ok().and_then(|(id, cfg)| {
                Reporter::start(Telegram::from_env(&cfg).ok().as_ref(), id)
            });
            report(Fault::StartupConfig);
            if let Some(reporter) = reporter {
                reporter.shutdown().await;
            } else {
                warn!("startup error could not be sent to the Telegram owner");
            }
            return Err(error);
        }
    };
    let telegram = Telegram::from_env(&cfg.channels.telegram);
    let reporter = Reporter::start(telegram.as_ref().ok(), cfg.acl.owner.telegram_user_id);
    if reporter.is_none() {
        warn!("Telegram owner notifications unavailable; check bot token, proxy and owner user ID");
    }
    let result = run(cfg, telegram, false).await;
    if let Some(reporter) = reporter { reporter.shutdown().await; }
    result
}

async fn run(cfg: Arc<Config>, telegram: Result<Telegram>, rehearsal: bool) -> Result<()> {
    let mut config_watcher = config_watch::ConfigWatcher::new(&cfg)
        .inspect_err(|_| report(Fault::StartupConfig))?;
    let owner = &cfg.acl.owner;
    if owner.telegram_user_id == 0 && owner.qq_user_id == 0 {
        warn!("没有设置主人的 ID（OWNER_TELEGRAM_ID / OWNER_QQ_ID）：没人能使用主人权限，日志会打印发信人的 ID");
    }
    let store = store::open(&cfg.runtime.mongo).await
        .inspect_err(|_| report(Fault::StartupStore))?;
    let models = Arc::new(Models::new(&cfg, store.clone()).await
        .inspect_err(|_| report(Fault::StartupModels))?);

    let (events_tx, mut events) = mpsc::channel::<Event>(256);
    let (inbound_tx, mut inbound) = mpsc::channel(256);
    let mut outlets = Outlets::default();

    match telegram {
        Ok(mut tg) => match tg.identify().await {
            Ok(()) => {
                outlets.telegram = Some(tg.clone());
                tokio::spawn(tg.run(inbound_tx.clone()));
                info!("telegram connected");
            }
            Err(e) => {
                report(Fault::TelegramIdentity);
                warn!("telegram unavailable: {e:#}");
            }
        },
        Err(e) => warn!("telegram disabled: {e:#}"),
    }
    let qq = &cfg.channels.qq;
    match (&qq.url, qq.enabled) {
        (Some(url), true) if !rehearsal => outlets.qq = Some(channels::qq::spawn(url.clone(), qq.token.clone(), inbound_tx.clone())),
        (None, true) => warn!("qq disabled: {} is not set", qq.url_env),
        _ => {}
    }
    drop(inbound_tx);
    if !rehearsal && outlets.telegram.is_none() && outlets.qq.is_none() {
        report(Fault::StartupChannels);
        anyhow::bail!("没有可用的聊天渠道：请配置 TELEGRAM_BOT_TOKEN 或 ONEBOT_URL");
    }

    let control = control::ControlPlane::load(&store).await;
    let (cfg_tx, cfg_rx) = tokio::sync::watch::channel(cfg.clone());
    let mut bot = Bot::new(cfg.clone(), control.clone(), store.clone(), models, outlets.clone(), events_tx.clone()).await
        .inspect_err(|_| report(Fault::StartupRuntime))?;
    if rehearsal {
        info!("AGLI is up");
        return Ok(());
    }
    let watchdog_handle = control::spawn_watchdog(control.clone(), cfg_rx.clone(), events_tx.clone(), Duration::from_secs(15));

    // The bounded actor channel can fill while a turn is running. Keep that backpressure
    // in the relay so ingress continues looking for owner controls in arrival order.
    let (dispatch, mut pending) = mpsc::unbounded_channel();
    let relay = {
        let tx = events_tx.clone();
        tokio::spawn(async move {
            while let Some(event) = pending.recv().await {
                if tx.send(event).await.is_err() { break }
            }
        })
    };
    let forwarder = {
        let control = control.clone();
        tokio::spawn(async move {
            let mut shutdown = control.shutdown_token();
            loop {
                let env = tokio::select! {
                    biased;
                    _ = shutdown.cancelled() => break,
                    env = inbound.recv() => env,
                };
                let Some(env) = env else { break };
                let cfg = cfg_rx.borrow().clone();
                if try_handle_fast_control(&cfg, &store, &outlets, &control, &dispatch, &env).await {
                    continue;
                }
                if dispatch.send(Event::Inbound(env)).is_err() { break }
            }
        })
    };
    {
        let tx = events_tx.clone();
        let every = Duration::from_secs(cfg.runtime.heartbeat.tick_s.max(10));
        tokio::spawn(async move {
            let mut interval = tokio::time::interval(every);
            loop {
                interval.tick().await;
                if tx.send(Event::Tick).await.is_err() {
                    break;
                }
            }
        });
    }

    let mut queued = WorkQueue::new();
    let mut config_poll = tokio::time::interval(Duration::from_secs(2));
    config_poll.set_missed_tick_behavior(tokio::time::MissedTickBehavior::Skip);
    bot.start_media();
    info!("{}", evolution::describe_release(&cfg.data_dir()));
    info!("AGLI is up");
    let signal = tokio::signal::ctrl_c();
    tokio::pin!(signal);
    loop {
        let active_cfg = bot.cfg();
        tokio::select! {
            _ = &mut signal => break,
            _ = config_poll.tick() => {
                if bot.reload_config(&mut config_watcher) { cfg_tx.send_replace(bot.cfg()); }
            },
            work = recv_work(&mut events, &mut queued, &active_cfg.acl, &active_cfg.runtime.session) => match work {
                Some(work) => tokio::select! {
                    _ = &mut signal => break,
                    _ = bot.handle(work) => {}
                },
                None => break,
            },
        }
    }
    control.shutdown().await;
    relay.abort();
    control.jobs().stop_all().await;
    let _ = watchdog_handle.await;
    let _ = forwarder.await;
    info!("bye");
    Ok(())
}
