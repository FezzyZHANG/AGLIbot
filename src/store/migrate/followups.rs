use super::*;
use crate::store::{ReviewCategory, TaskFollowup, TaskKind, TaskRecord, ThreadRef};
use crate::work::board::{BoardFile, validate_id};
use sha2::{Digest, Sha256};
use std::collections::BTreeMap;
use std::path::Path;

fn header(line: &str) -> Option<(ThreadRef, &str, chrono::NaiveDateTime)> {
    let rest = line.strip_prefix("- ")?;
    let (date, entry) = rest.split_once(" 补充（")?;
    let date =
        chrono::NaiveDateTime::parse_from_str(&format!("2000-{date}"), "%Y-%m-%d %H:%M").ok()?;
    let (origin, body) = entry.split_once("）：")?;
    let mut fields = origin.split(" / ");
    let platform = fields.next()?.to_owned();
    let chat_id = fields.next()?.to_owned();
    let msg = fields.next()?;
    if fields.next().is_some() || platform.is_empty() || chat_id.is_empty() {
        return None;
    }
    Some((
        ThreadRef {
            platform,
            chat_id,
            message_id: (msg != "无消息编号").then(|| msg.to_owned()),
        },
        body,
        date,
    ))
}

fn followup_time(
    date: chrono::NaiveDateTime,
    created: chrono::DateTime<chrono::Utc>,
) -> Option<chrono::DateTime<chrono::Utc>> {
    use chrono::{Datelike, Local, TimeZone, Utc};
    let year = created.with_timezone(&Local).year();
    [year, year - 1, year + 1]
        .into_iter()
        .filter_map(|year| Local.from_local_datetime(&date.with_year(year)?).single())
        .map(|ts| ts.with_timezone(&Utc))
        .min_by_key(|ts| (*ts - created).num_seconds().unsigned_abs())
}

pub(crate) fn import_followups(
    task: &mut TaskRecord,
    text: &str,
    reviews: &[ReviewItem],
) -> Result<bool> {
    let hash = format!("{:x}", Sha256::digest(text.as_bytes()));
    if let Some(previous) = &task.legacy_followups_sha256 {
        ensure!(previous == &hash, "legacy followups changed after import");
        return Ok(false);
    }
    let mut starts = Vec::new();
    let mut offset = 0;
    for line in text.split_inclusive('\n') {
        if header(line).is_some() || offset == 0 {
            starts.push(offset);
        }
        offset += line.len();
    }
    starts.push(text.len());
    let category = match task.kind {
        TaskKind::Research => ReviewCategory::Verify,
        TaskKind::Code => ReviewCategory::Act,
    };
    let mut receipts: Vec<_> = reviews
        .iter()
        .filter(|r| {
            r.category == category && r.payload["task_id"].as_str() == Some(task.id.as_str())
        })
        .filter_map(|r| {
            let end = usize::try_from(r.payload["reviewed_followups_bytes"].as_u64()?).ok()?;
            let round = u32::try_from(r.payload["work_round"].as_u64()?).ok()?;
            (round > 0 && starts.binary_search(&end).is_ok()).then_some((r.id, end, round))
        })
        .collect();
    receipts.sort_unstable();
    for pair in starts.windows(2) {
        let chunk = &text[pair[0]..pair[1]];
        let (thread, body, ts, consumed_round) = match header(chunk) {
            Some((thread, body, date)) => (
                thread,
                body.trim_end_matches(['\r', '\n']),
                followup_time(date, task.created).unwrap_or(task.updated),
                receipts
                    .iter()
                    .find(|(_, end, _)| *end >= pair[1])
                    .map(|r| r.2),
            ),
            None => (
                ThreadRef {
                    platform: String::new(),
                    chat_id: String::new(),
                    message_id: None,
                },
                chunk,
                task.updated,
                None,
            ),
        };
        let seq = task
            .max_followup_seq()
            .checked_add(1)
            .context("followup sequence exhausted")?;
        if let Some(round) = consumed_round {
            task.current_round = task.current_round.max(round);
        }
        if !thread.platform.is_empty() && !task.threads.contains(&thread) {
            task.threads.push(thread.clone());
        }
        task.followups.push(TaskFollowup {
            seq,
            ts,
            body: body.into(),
            thread,
            consumed_round,
        });
    }
    task.legacy_followups_sha256 = Some(hash);
    Ok(true)
}

pub(super) async fn plan(
    store: &MongoStore,
    work: &Path,
    reviews: &[ReviewItem],
) -> Result<Vec<TaskRecord>> {
    let board = work.join("board.yaml");
    let mut metadata = BTreeMap::new();
    if board.try_exists()? {
        let file: BoardFile = serde_yaml::from_slice(&std::fs::read(board)?)?;
        for task in file.tasks {
            validate_id(&task.id)?;
            ensure!(
                metadata.insert(task.id.clone(), task).is_none(),
                "duplicate legacy task ID"
            );
        }
    }
    let dir = work.join("tasks");
    let mut changed = Vec::new();
    if dir.try_exists()? {
        for entry in std::fs::read_dir(dir)? {
            let entry = entry?;
            if !entry.file_type()?.is_dir() {
                continue;
            }
            let path = entry.path().join("followups.md");
            if !path.try_exists()? {
                continue;
            }
            let id = entry
                .file_name()
                .into_string()
                .map_err(|_| anyhow::anyhow!("invalid task directory"))?;
            validate_id(&id)?;
            let mut task = match store.task(&id).await? {
                Some(task) => {
                    metadata.remove(&id);
                    task
                }
                None => metadata
                    .remove(&id)
                    .context("followups without task metadata")?,
            };
            if import_followups(&mut task, &std::fs::read_to_string(path)?, reviews)? {
                changed.push(task);
            }
        }
    }
    // Complete the entire initial board before startup, including tasks without followups.
    for (id, task) in metadata {
        if store.task(&id).await?.is_none() {
            changed.push(task);
        }
    }
    Ok(changed)
}
