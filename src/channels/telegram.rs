//! Telegram Bot API over long polling.

use std::time::Duration;

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};

use super::{Attachment, AttachmentKind, Envelope};
use crate::config::TelegramCfg;

/// Telegram's limit is 4096 UTF-16 units; stay well under it in chars.
const CHUNK_CHARS: usize = 3500;

/// Cloneable: one copy polls (it owns the offset), others only send.
/// The token is in every request URL, so every reqwest error here drops the URL before it can be logged.
#[derive(Clone)]
pub struct Telegram {
    http: reqwest::Client,
    file_http: reqwest::Client,
    base: String,
    offset: i64,
    poll_timeout_s: u64,
    /// The bot's own id and username, for detecting @mentions and replies to it in groups.
    me_id: i64,
    me_username: String,
}

impl Telegram {
    #[cfg(test)]
    pub(crate) fn fixture(base: String) -> Self {
        assert!(base.starts_with("http://127.0.0.1:"));
        let builder = || http_builder(None).unwrap().no_proxy();
        Self {
            http: builder().build().map_err(reqwest::Error::without_url).unwrap(),
            file_http: file_http_client(builder()).unwrap(),
            base,
            offset: 0,
            poll_timeout_s: 1,
            me_id: 1,
            me_username: "fixture".into(),
        }
    }

    pub fn from_env(cfg: &TelegramCfg) -> Result<Self> {
        let token = std::env::var("TELEGRAM_BOT_TOKEN").context("TELEGRAM_BOT_TOKEN is not set")?;
        let http = http_client(cfg)?;
        let file_http = file_http_client(http_builder(cfg.proxy.as_deref())?)?;
        Ok(Telegram {
            http,
            file_http,
            base: format!("https://api.telegram.org/bot{token}"),
            offset: 0,
            poll_timeout_s: cfg.poll_timeout_s,
            me_id: 0,
            me_username: String::new(),
        })
    }

    /// Learn who the bot is; needed before polling groups.
    pub async fn identify(&mut self) -> Result<()> {
        let v: Value = self.http.get(format!("{}/getMe", self.base)).send().await.map_err(reqwest::Error::without_url)?.json().await.map_err(reqwest::Error::without_url)?;
        if v.get("ok").and_then(Value::as_bool) != Some(true) {
            bail!("getMe failed: {v}");
        }
        self.me_id = v.pointer("/result/id").and_then(Value::as_i64).unwrap_or(0);
        self.me_username = v.pointer("/result/username").and_then(Value::as_str).unwrap_or_default().to_string();
        Ok(())
    }

    /// Poll forever, forwarding messages; transient errors back off and retry.
    pub async fn run(mut self, tx: tokio::sync::mpsc::Sender<Envelope>) {
        loop {
            match self.poll().await {
                Ok(envs) => {
                    for env in envs {
                        if tx.send(env).await.is_err() {
                            return;
                        }
                    }
                }
                Err(_) if tx.is_closed() => return,
                Err(e) => {
                    crate::error_report::report(crate::error_report::Fault::TelegramPoll);
                    tracing::warn!("telegram poll failed: {e:#}");
                    tokio::time::sleep(Duration::from_secs(5)).await;
                }
            }
        }
    }

    pub async fn poll(&mut self) -> Result<Vec<Envelope>> {
        let resp = self
            .http
            .get(format!("{}/getUpdates", self.base))
            .query(&[
                ("timeout", self.poll_timeout_s.to_string()),
                ("offset", self.offset.to_string()),
                ("allowed_updates", r#"["message"]"#.to_string()),
            ])
            .timeout(Duration::from_secs(self.poll_timeout_s + 10))
            .send()
            .await
            .map_err(reqwest::Error::without_url)?;
        let v: Value = resp.json().await.map_err(reqwest::Error::without_url)?;
        if v.get("ok").and_then(Value::as_bool) != Some(true) {
            bail!("getUpdates failed: {v}");
        }
        let mut out = Vec::new();
        for update in v["result"].as_array().into_iter().flatten() {
            if let Some(id) = update.get("update_id").and_then(Value::as_i64) {
                self.offset = self.offset.max(id + 1);
            }
            if let Some(env) = parse_message(update.get("message").unwrap_or(&Value::Null), self.me_id, &self.me_username) {
                out.push(env);
            }
        }
        Ok(out)
    }

    /// Resolve a file id through the Bot API, then download it from the Telegram file endpoint.
    pub async fn fetch_file(&self, file_id: &str, max: usize) -> Result<Vec<u8>> {
        let v: Value = self.http.get(format!("{}/getFile", self.base)).query(&[("file_id", file_id)])
            .send().await.map_err(reqwest::Error::without_url)?
            .json().await.map_err(reqwest::Error::without_url)?;
        let Some(path) = v.pointer("/result/file_path").and_then(Value::as_str) else { bail!("getFile returned no path") };
        let url = format!("{}/{path}", self.base.replacen("/bot", "/file/bot", 1));
        tokio::time::timeout(super::urls::DOWNLOAD_TIMEOUT, async {
            let response = self.file_http.get(url).send().await.map_err(reqwest::Error::without_url)?;
            ensure!(response.status().is_success(), "平台附件下载失败");
            super::read_capped(response, max).await
        }).await.context("平台附件下载超时")?
    }

    pub async fn send(&self, chat_id: &str, text: &str) -> Result<()> {
        for chunk in chunks(text, CHUNK_CHARS) {
            let v: Value = self
                .http
                .post(format!("{}/sendMessage", self.base))
                .json(&json!({"chat_id": chat_id, "text": chunk}))
                .send()
                .await
                .map_err(reqwest::Error::without_url)?
                .json()
                .await
                .map_err(reqwest::Error::without_url)?;
            if v.get("ok").and_then(Value::as_bool) != Some(true) {
                bail!("sendMessage failed: {v}");
            }
        }
        Ok(())
    }
}

fn http_client(cfg: &TelegramCfg) -> Result<reqwest::Client> {
    http_builder(cfg.proxy.as_deref())?
        .timeout(Duration::from_secs(cfg.poll_timeout_s + 10))
        .build()
        .map_err(reqwest::Error::without_url)
        .context("building Telegram HTTP client")
}

fn file_http_client(builder: reqwest::ClientBuilder) -> Result<reqwest::Client> {
    builder
        .redirect(reqwest::redirect::Policy::none())
        .build()
        .map_err(reqwest::Error::without_url)
        .context("building Telegram file HTTP client")
}

fn http_builder(proxy: Option<&str>) -> Result<reqwest::ClientBuilder> {
    let mut builder = reqwest::Client::builder().connect_timeout(Duration::from_secs(10));
    if let Some(proxy) = proxy {
        let proxy = reqwest::Proxy::all(proxy)
            .map_err(reqwest::Error::without_url)
            .context("invalid Telegram proxy URL")?;
        builder = builder.proxy(proxy);
    }
    Ok(builder)
}

/// A photo or sticker as its placeholder and reference. Animated and video stickers keep only the
/// placeholder: nothing here decodes TGS or WebM.
fn media(msg: &Value) -> Option<(&'static str, Option<Attachment>)> {
    let attachment = |kind, file: &Value| Some(Attachment {
        kind,
        url: None,
        file_id: Some(file.get("file_id")?.as_str()?.to_string()),
        name: file.get("file_name").and_then(Value::as_str).map(String::from),
        size: file.get("file_size").and_then(Value::as_u64),
        quoted_from: None,
        media_id: None,
    });
    if let Some(sizes) = msg.get("photo").and_then(Value::as_array) {
        // Sizes run smallest to largest; one photo, not several images.
        return Some(("[图片]", attachment(AttachmentKind::Image, sizes.last()?)));
    }
    if let Some(file) = msg.get("document") {
        return Some(("[文件]", attachment(AttachmentKind::File, file)));
    }
    let sticker = msg.get("sticker")?;
    let moving = sticker.get("is_animated").and_then(Value::as_bool).unwrap_or(false)
        || sticker.get("is_video").and_then(Value::as_bool).unwrap_or(false);
    Some(("[动画表情]", if moving { None } else { attachment(AttachmentKind::Sticker, sticker) }))
}

fn parse_message(msg: &Value, me_id: i64, me_username: &str) -> Option<Envelope> {
    let (placeholder, attachment) = media(msg).map_or((None, None), |(p, a)| (Some(p), a));
    let written = msg.get("text").or_else(|| msg.get("caption")).and_then(Value::as_str);
    let text = match (placeholder, written) {
        (Some(placeholder), Some(written)) => format!("{placeholder} {written}"),
        (Some(placeholder), None) => placeholder.to_string(),
        (None, Some(written)) => written.to_string(),
        (None, None) => return None,
    };
    let from = msg.get("from")?;
    let chat = msg.get("chat")?;
    let chat_type = chat.get("type")?.as_str()?;
    let replied_to_me = me_id != 0 && msg.pointer("/reply_to_message/from/id").and_then(Value::as_i64) == Some(me_id);
    let quoted = msg.get("reply_to_message").and_then(|replied| Some(Attachment {
        quoted_from: Some(replied.pointer("/from/first_name").and_then(Value::as_str).unwrap_or("引用消息").into()),
        ..media(replied)?.1?
    }));
    let forwarded = ["forward_origin", "forward_from", "forward_from_chat", "forward_sender_name", "forward_date"]
        .iter().any(|key| msg.get(*key).is_some_and(|v| !v.is_null()));
    let authored = if forwarded { "" } else { written.unwrap_or_default() };
    let mentioned = !me_username.is_empty() && authored.contains(&format!("@{me_username}"));
    let mut attachments = Vec::new();
    if !forwarded {
        attachments.extend(attachment);
        attachments.extend(quoted);
        attachments.extend(super::urls::authored_links(authored));
        attachments.extend(msg.get("entities").or_else(|| msg.get("caption_entities")).and_then(Value::as_array)
            .into_iter().flatten().filter(|e| e["type"] == "text_link").filter_map(|e| e["url"].as_str())
            .flat_map(super::urls::authored_links).take(4));
    }
    Some(Envelope {
        authored_text: authored.into(), notice: false, attachments,
        arrived: Some(tokio::time::Instant::now()),
        platform: "telegram",
        chat_id: chat.get("id")?.as_i64()?.to_string(),
        message_id: msg.get("message_id").and_then(Value::as_i64).map(|id| id.to_string()),
        sender_id: from.get("id")?.as_i64()?.to_string(),
        sender_name: from.get("first_name").and_then(Value::as_str).unwrap_or_default().to_string(),
        sender_is_bot: from.get("is_bot").and_then(Value::as_bool).unwrap_or(false),
        is_group: chat_type != "private",
        mentions_me: replied_to_me || mentioned,
        text,
    })
}

pub(crate) fn chunks(text: &str, max_chars: usize) -> Vec<String> {
    let chars: Vec<char> = text.chars().collect();
    chars.chunks(max_chars).map(|c| c.iter().collect()).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_private_text_message() {
        let msg = json!({
            "message_id": 1,
            "from": {"id": 42, "is_bot": false, "first_name": "F"},
            "chat": {"id": 42, "type": "private"},
            "text": "在吗"
        });
        let env = parse_message(&msg, 7, "aglibot").unwrap();
        assert_eq!((env.chat_id.as_str(), env.sender_id.as_str(), env.is_group), ("42", "42", false));
        assert!(!env.mentions_me);
        assert_eq!(env.message_id.as_deref(), Some("1"));
        assert!(parse_message(&json!({"from": {"id": 1}, "chat": {"id": 1, "type": "private"}}), 7, "x").is_none());
    }

    #[test]
    fn detects_mentions_and_replies_in_groups() {
        let group = |extra: Value| {
            let mut m = json!({"message_id": 2, "from": {"id": 5, "first_name": "A"}, "chat": {"id": -100, "type": "supergroup"}, "text": "hi"});
            for (k, v) in extra.as_object().unwrap() {
                m[k] = v.clone();
            }
            parse_message(&m, 7, "aglibot").unwrap()
        };
        assert!(!group(json!({})).mentions_me);
        assert!(group(json!({"text": "@aglibot 你怎么看"})).mentions_me);
        assert!(group(json!({"reply_to_message": {"from": {"id": 7}}})).mentions_me);
    }

    #[test]
    fn photos_and_stickers_carry_references_and_placeholders() {
        let base = |extra: Value| {
            let mut m = json!({"message_id": 3, "from": {"id": 5, "first_name": "A"}, "chat": {"id": 5, "type": "private"}});
            for (k, v) in extra.as_object().unwrap() {
                m[k] = v.clone();
            }
            parse_message(&m, 7, "aglibot")
        };
        let photo = base(json!({"caption": "/看 @aglibot", "photo": [
            {"file_id": "small", "file_size": 10}, {"file_id": "large", "file_size": 2000},
        ]})).unwrap();
        // Transcript and command-caption provenance are kept separately.
        assert_eq!(photo.text, "[图片] /看 @aglibot");
        assert!(photo.mentions_me);
        assert_eq!(photo.attachments.len(), 1);
        assert_eq!(photo.attachments[0].file_id.as_deref(), Some("large"));
        assert_eq!(photo.attachments[0].size, Some(2000));
        assert!(matches!(photo.attachments[0].kind, AttachmentKind::Image));
        let doc = base(json!({"document":{"file_id":"report","file_name":"报告.xlsx","file_size":42},
            "caption":"看这个和 https://example.com/a", "reply_to_message":{"text":"https://other.example/private","from":{"id":8}}})).unwrap();
        assert_eq!(doc.authored_text, "看这个和 https://example.com/a");
        assert_eq!(doc.attachments.len(), 2);
        assert_eq!(doc.attachments[0].name.as_deref(), Some("报告.xlsx"));
        assert_eq!(doc.attachments[1].url.as_deref(), Some("https://example.com/a"));
        let linked = base(json!({"text":"见这里","entities":[{"type":"text_link","url":"https://example.com/b"}],
            "reply_to_message":{"document":{"file_id":"q","file_name":"quoted.pdf"}}})).unwrap();
        assert!(linked.attachments[0].quoted_from.is_some());
        assert_eq!(linked.attachments[1].url.as_deref(), Some("https://example.com/b"));
        for field in ["forward_origin", "forward_from"] {
            let forwarded = base(json!({field:{"id":1},"document":{"file_id":"secret"},
                "caption":"/task https://example.com/private","caption_entities":[{"type":"text_link","url":"https://example.com/b"}]})).unwrap();
            assert!(forwarded.authored_text.is_empty() && forwarded.attachments.is_empty());
            assert!(forwarded.text.contains("https://example.com/private"));
        }

        let sticker = base(json!({"sticker": {"file_id": "s", "is_animated": false, "is_video": false}})).unwrap();
        assert_eq!(sticker.text, "[动画表情]");
        assert!(matches!(sticker.attachments[0].kind, AttachmentKind::Sticker));
        for flag in ["is_animated", "is_video"] {
            let moving = base(json!({"sticker": {"file_id": "s", flag: true}})).unwrap();
            assert_eq!(moving.text, "[动画表情]");
            assert!(moving.attachments.is_empty());
        }
        assert!(base(json!({"voice": {"file_id": "v"}})).is_none());
    }

    #[test]
    fn chunks_respect_char_boundaries() {
        let text = "汉".repeat(7);
        assert_eq!(chunks(&text, 3), ["汉汉汉", "汉汉汉", "汉"]);
        assert!(chunks("", 3).is_empty());
    }

    #[test]
    fn a_replied_to_photo_comes_along_with_its_sender() {
        let msg = json!({
            "message_id": 2, "text": "这是啥", "from": {"id": 1, "first_name": "乙"}, "chat": {"id": 5, "type": "group"},
            "reply_to_message": {"message_id": 1, "from": {"id": 3, "first_name": "甲"},
                "photo": [{"file_id": "small"}, {"file_id": "large"}]},
        });
        let env = parse_message(&msg, 9, "bot").unwrap();
        assert_eq!(env.text, "这是啥");
        assert_eq!(env.attachments.len(), 1);
        assert_eq!(env.attachments[0].file_id.as_deref(), Some("large"));
        assert_eq!(env.attachments[0].quoted_from.as_deref(), Some("甲"));
    }

    fn proxied_telegram(base: &str, proxy: std::net::SocketAddr) -> Telegram {
        let cfg = TelegramCfg {
            poll_timeout_s: 1,
            proxy_env: None,
            proxy: Some(format!("http://{proxy}")),
        };
        Telegram {
            http: http_client(&cfg).unwrap(),
            file_http: file_http_client(http_builder(cfg.proxy.as_deref()).unwrap()).unwrap(),
            base: base.into(),
            offset: 0,
            poll_timeout_s: cfg.poll_timeout_s,
            me_id: 0,
            me_username: String::new(),
        }
    }

    #[tokio::test]
    async fn polling_and_sending_use_configured_proxy() {
        use std::io::{Read, Write};
        use std::net::TcpListener;

        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let mut tg = proxied_telegram("http://telegram.invalid/bot-test", listener.local_addr().unwrap());
        let server = std::thread::spawn(move || {
            let mut requests = Vec::new();
            for _ in 0..2 {
                let (mut socket, _) = listener.accept().unwrap();
                socket.set_read_timeout(Some(Duration::from_secs(5))).unwrap();
                let mut request = Vec::new();
                let mut byte = [0; 1];
                while !request.ends_with(b"\r\n\r\n") {
                    socket.read_exact(&mut byte).unwrap();
                    request.push(byte[0]);
                }
                let headers = String::from_utf8(request).unwrap();
                let length = headers.lines().find_map(|line| {
                    let (name, value) = line.split_once(':')?;
                    name.eq_ignore_ascii_case("content-length").then(|| value.trim().parse::<usize>().unwrap())
                }).unwrap_or(0);
                socket.read_exact(&mut vec![0; length]).unwrap();
                requests.push(headers.lines().next().unwrap().to_string());
                let body = r#"{"ok":true,"result":[]}"#;
                write!(socket, "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}", body.len()).unwrap();
            }
            requests
        });
        assert!(tg.poll().await.unwrap().is_empty());
        tg.send("42", "proxy test").await.unwrap();
        let requests = server.join().unwrap();
        assert!(requests[0].starts_with("GET http://telegram.invalid/bot-test/getUpdates?"));
        assert_eq!(requests[1], "POST http://telegram.invalid/bot-test/sendMessage HTTP/1.1");
    }

    async fn fetch_file_through_proxy(file_reply: &[u8], max: usize) -> Result<Vec<u8>> {
        use tokio::io::{AsyncReadExt, AsyncWriteExt};

        let listener = tokio::net::TcpListener::bind("127.0.0.1:0").await.unwrap();
        let tg = proxied_telegram("http://telegram.invalid/botSECRET", listener.local_addr().unwrap());
        let body = r#"{"ok":true,"result":{"file_path":"photos/test.jpg"}}"#;
        let lookup_reply = format!("HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{body}", body.len());
        let mut replies = [lookup_reply.as_bytes(), file_reply].into_iter();
        let mut requests = Vec::new();
        let serve = async {
            loop {
                let (mut socket, _) = listener.accept().await.unwrap();
                let mut request = Vec::new();
                while !request.ends_with(b"\r\n\r\n") {
                    request.push(socket.read_u8().await.unwrap());
                }
                let headers = std::str::from_utf8(&request).unwrap();
                requests.push(headers.lines().next().unwrap().to_owned());
                // Answer any unexpected follow-up so the request assertion can catch it immediately.
                let reply = replies.next().unwrap_or(b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
                socket.write_all(reply).await.unwrap();
            }
        };
        let result = tokio::select! {
            result = tg.fetch_file("f", max) => result,
            () = serve => unreachable!(),
        };
        assert_eq!(requests, [
            "GET http://telegram.invalid/botSECRET/getFile?file_id=f HTTP/1.1",
            "GET http://telegram.invalid/file/botSECRET/photos/test.jpg HTTP/1.1",
        ]);
        result
    }

    #[tokio::test]
    async fn file_lookup_and_download_use_configured_proxy() {
        let bytes = fetch_file_through_proxy(
            b"HTTP/1.1 200 OK\r\nContent-Length: 3\r\nConnection: close\r\n\r\nabc", 3,
        ).await.unwrap();
        assert_eq!(bytes, b"abc");
    }

    #[tokio::test]
    async fn file_download_rejects_redirects() {
        let error = fetch_file_through_proxy(
            b"HTTP/1.1 302 Found\r\nLocation: /redirected-file\r\nContent-Length: 0\r\nConnection: close\r\n\r\n", 3,
        ).await.unwrap_err();
        assert_eq!(error.to_string(), "平台附件下载失败");
    }

    #[tokio::test]
    async fn file_download_enforces_size_limit() {
        let error = fetch_file_through_proxy(b"HTTP/1.1 200 OK\r\nConnection: close\r\n\r\nabcd", 3)
            .await.unwrap_err();
        assert!(error.is::<super::super::TooLarge>());
    }

    #[tokio::test]
    async fn request_errors_never_contain_the_token() {
        use std::io::{Read, Write};
        use std::net::TcpListener;

        async fn errors(base: String) -> Vec<anyhow::Error> {
            let mut tg = Telegram::fixture(base);
            vec![
                tg.identify().await.unwrap_err(),
                tg.poll().await.unwrap_err(),
                tg.send("42", "hi").await.unwrap_err(),
                tg.fetch_file("f", 1024).await.unwrap_err(),
            ]
        }

        // Connection refused.
        let closed = TcpListener::bind("127.0.0.1:0").unwrap().local_addr().unwrap();
        let mut seen = errors(format!("http://{closed}/botSECRET")).await;

        // A proxy or gateway answering with something other than JSON.
        let listener = TcpListener::bind("127.0.0.1:0").unwrap();
        let open = listener.local_addr().unwrap();
        std::thread::spawn(move || {
            for socket in listener.incoming() {
                let mut socket = socket.unwrap();
                let _ = socket.read(&mut [0; 4096]).unwrap();
                write!(socket, "HTTP/1.1 502 Bad Gateway\r\nContent-Length: 3\r\nConnection: close\r\n\r\nbad").unwrap();
            }
        });
        seen.extend(errors(format!("http://{open}/botSECRET")).await);

        // A successful lookup followed by a truncated file response.
        let download = fetch_file_through_proxy(
            b"HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\nx", 1024,
        ).await.unwrap_err();
        assert!(download.is::<reqwest::Error>());
        seen.push(download);

        assert_eq!(seen.len(), 9);
        for error in seen {
            let text = format!("{error:#} {error:?}");
            assert!(!text.contains("SECRET"), "{text}");
        }
    }

    /// Reads bot metadata only; does not send messages or consume pending updates.
    #[tokio::test]
    #[ignore = "requires TELEGRAM_BOT_TOKEN, local proxy and network"]
    async fn live_telegram_proxy() -> Result<()> {
        dotenvy::dotenv().ok();
        let cfg = crate::config::Config::load(std::path::Path::new(env!("CARGO_MANIFEST_DIR")))?;
        let tg = Telegram::from_env(&cfg.channels.telegram)?;
        let response = tg.http.get(format!("{}/getMe", tg.base)).send().await.map_err(reqwest::Error::without_url)?;
        let value: Value = response.json().await.map_err(reqwest::Error::without_url)?;
        assert_eq!(value["ok"], true, "Telegram getMe failed");
        Ok(())
    }
}
