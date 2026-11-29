//! Convert legacy MongoDB records while AGLIbot is stopped.

use std::ffi::OsString;
use std::path::{Path, PathBuf};

mod followups;
pub(crate) use followups::import_followups;

use anyhow::{Context, Result, bail, ensure};
use mongodb::bson::{Bson, Document, doc};
use serde::de::DeserializeOwned;

use super::mongo::{MongoStore, kv_doc, review_doc, to_bson_doc};
use super::{
    AuditRecord, Episode, MediaRecord, MessageRecord, ModelCallRecord, Person, ReviewItem,
    StickerVector,
};
use crate::config::Config;
use crate::mind::state::{MIND_STATE_KEY, MindState};

const COLLECTIONS: &[&str] = &[
    "messages",
    "model_calls",
    "episodes",
    "persons",
    "audit",
    "reviews",
    "kv",
    "media",
    "sticker_vectors",
];
const LEGACY_ORDERED: &[&str] = &[
    "messages",
    "model_calls",
    "episodes",
    "lessons",
    "audit",
    "reviews",
];

pub(super) async fn has_legacy_schema(store: &MongoStore) -> Result<bool> {
    let names = store.db.list_collection_names().await?;
    if names.iter().any(|name| name == "_store_counters") {
        return Ok(true);
    }
    if names.iter().any(|name| name == "messages") {
        return has_legacy_order_index(store, "messages").await;
    }
    Ok(false)
}

async fn has_legacy_order_index(store: &MongoStore, name: &str) -> Result<bool> {
    Ok(store
        .collection(name)
        .list_index_names()
        .await?
        .iter()
        .any(|name| name == "_order_1"))
}

const HELP: &str = "aglibot migrate-bson [--preflight | --dry-run | --apply | --legacy-check | --check-rehearsal-layout | --backup DIR | --restore DIR | --copy-to-empty DIR]
--preflight is read-only: exit 0 ready, 3 migration needed, 1 error.
--legacy-check requires legacy or empty storage. --restore replaces the configured database from its matching backup; --copy-to-empty restores to an empty database. Stop all writers for backup, apply and restore.
--check-rehearsal-layout checks source directories before a copy. Use rehearse-startup on the copy.";

pub async fn run(args: impl IntoIterator<Item = OsString>) -> Result<i32> {
    let args: Vec<_> = args.into_iter().collect();
    if args == ["--help"] {
        println!("{HELP}");
        return Ok(0);
    }
    let mode = args.first().map_or(Some("--dry-run"), |s| s.to_str());
    let archive = matches!(mode, Some("--backup" | "--restore" | "--copy-to-empty"));
    ensure!(
        if archive {
            args.len() == 2
        } else {
            args.len() <= 1
                && matches!(
                    mode,
                    Some(
                        "--apply"
                            | "--dry-run"
                            | "--preflight"
                            | "--legacy-check"
                            | "--check-rehearsal-layout"
                    )
                )
        },
        "{HELP}"
    );
    let root = std::env::var_os("AGLI_ROOT")
        .map(PathBuf::from)
        .unwrap_or(std::env::current_dir()?);
    let cfg = Config::load(&root)?;
    check_database(&cfg.runtime.mongo.database)?;
    if let Ok(expected) = std::env::var("AGLI_EXPECT_DATABASE") {
        ensure!(expected == cfg.runtime.mongo.database, "database mismatch");
    }
    if mode == Some("--check-rehearsal-layout") {
        ensure!(
            cfg.runtime.data_dir == Path::new("data")
                && cfg.runtime.work_dir == Path::new("work")
                && cfg.runtime.mind_dir == Path::new("mind"),
            "unsupported rehearsal directory layout"
        );
        return Ok(0);
    }
    let store = MongoStore::connect(&cfg.runtime.mongo).await?;
    if archive {
        let dir = Path::new(&args[1]);
        match mode {
            Some("--backup") => super::snapshot::backup(&store, dir).await?,
            _ => super::snapshot::restore(&store, dir, mode == Some("--restore")).await?,
        }
        return Ok(0);
    }
    if mode == Some("--legacy-check") {
        for name in COLLECTIONS {
            ensure!(
                store
                    .raw(name)
                    .find_one(doc! {"record": {"$not": {"$type": "string"}}})
                    .await?
                    .is_none(),
                "native records require legacy backup restoration"
            );
        }
        ensure!(
            !store
                .db
                .list_collection_names()
                .await?
                .iter()
                .any(|s| s == "_counters" || s == "tasks"),
            "native schema requires legacy backup restoration"
        );
        return Ok(0);
    }
    let needed = migrate(
        &store,
        &cfg.data_dir(),
        &cfg.work_dir(),
        mode == Some("--apply"),
    )
    .await?;
    Ok(if needed && mode == Some("--preflight") {
        3
    } else {
        0
    })
}

fn check_database(name: &str) -> Result<()> {
    ensure!(
        !["admin", "local", "config"].contains(&name),
        "reserved database"
    );
    Ok(())
}

async fn review_items(store: &MongoStore) -> Result<(Vec<ReviewItem>, u64)> {
    let mut cursor = store.raw("reviews").find(doc! {}).await?;
    let mut items = std::collections::BTreeMap::new();
    let mut duplicates = 0;
    while cursor.advance().await? {
        let mut doc = cursor.deserialize_current()?.to_document()?;
        let (item, bytes): (ReviewItem, _) = match doc.get_str("record") {
            Ok(json) => (serde_json::from_str(json)?, json.as_bytes().to_vec()),
            Err(_) => {
                doc.remove("_id");
                let bytes = mongodb::bson::to_vec(&doc)?;
                (super::mongo::decode_review(doc)?, bytes)
            }
        };
        match items.entry(item.id) {
            std::collections::btree_map::Entry::Occupied(old) => {
                let (_, original) = old.get();
                ensure!(original == &bytes, "conflicting review IDs");
                duplicates += 1;
            }
            std::collections::btree_map::Entry::Vacant(entry) => {
                entry.insert((item, bytes));
            }
        }
    }
    Ok((
        items.into_values().map(|(item, _)| item).collect(),
        duplicates,
    ))
}

fn review_fields(item: &ReviewItem) -> impl serde::Serialize + PartialEq + '_ {
    (
        item.id,
        item.ts.timestamp_millis(),
        item.category,
        item.status,
        &item.payload,
        &item.verdict,
    )
}

// Compare the legacy source graph (including duplicate IDs) before and after conversion.
async fn episode_graph(store: &MongoStore) -> Result<Vec<(String, Vec<String>)>> {
    let mut cursor = store.raw("episodes").find(doc! {}).await?;
    let mut graph = Vec::new();
    while cursor.advance().await? {
        let doc = cursor.deserialize_current()?.to_document()?;
        let ep: Episode = match doc.get_str("record") {
            Ok(json) => serde_json::from_str(json)?,
            Err(_) => super::mongo::from_bson_doc(doc)?,
        };
        graph.push((ep.id, ep.sources));
    }
    graph.sort();
    Ok(graph)
}

fn receipt(name: &str, values: &[impl serde::Serialize]) -> Result<()> {
    use sha2::{Digest, Sha256};
    let hash = Sha256::digest(serde_json::to_vec(values)?);
    println!("{name} {} {hash:x}", values.len());
    Ok(())
}

async fn migrate(store: &MongoStore, data: &Path, work: &Path, apply: bool) -> Result<bool> {
    let mind_state = if store
        .raw("kv")
        .find_one(doc! { "_id": MIND_STATE_KEY })
        .await?
        .is_none()
    {
        let path = data.join("state").join("state.json");
        match tokio::fs::read(&path).await {
            Ok(bytes) => {
                let state: serde_json::Value = serde_json::from_slice(&bytes)
                    .with_context(|| format!("invalid mind state in {}", path.display()))?;
                serde_json::from_value::<MindState>(state.clone())
                    .with_context(|| format!("invalid mind state in {}", path.display()))?;
                Some(kv_doc(MIND_STATE_KEY, &state)?)
            }
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => None,
            Err(err) => return Err(err).with_context(|| format!("reading {}", path.display())),
        }
    } else {
        None
    };

    println!(
        "{}",
        if apply {
            "Preflight for BSON migration"
        } else {
            "BSON migration dry run"
        }
    );
    let mut needed = has_legacy_schema(store).await? || mind_state.is_some();
    let mut physical = Vec::new();
    for &name in COLLECTIONS {
        let total = store.collection(name).count_documents(doc! {}).await?;
        physical.push((name, total));
        let count = convert_collection(store, name, false).await?;
        needed |= count > 0;
        println!("{name}: {count} legacy / {total} physical");
    }
    let (reviews, duplicates) = review_items(store).await?;
    let tasks = followups::plan(store, work, &reviews).await?;
    needed |= !tasks.is_empty();
    let names = store.db.list_collection_names().await?;
    for &name in LEGACY_ORDERED {
        if names.iter().any(|s| s == name) {
            needed |= has_legacy_order_index(store, name).await?;
        }
    }
    let max_id = i64::try_from(reviews.last().map_or(0, |r| r.id))?;
    println!("Highest existing review ID: {max_id}");
    println!(
        "Import mind_state from state.json: {}",
        mind_state.is_some()
    );

    let graph = episode_graph(store).await?;
    let archived: std::collections::HashSet<_> =
        graph.iter().flat_map(|(_, sources)| sources).collect();
    receipt("episode_graph", &graph)?;
    receipt(
        "active_episode_ids",
        &graph
            .iter()
            .map(|e| &e.0)
            .filter(|id| !archived.contains(id))
            .collect::<Vec<_>>(),
    )?;
    receipt(
        "review_fields",
        &reviews.iter().map(review_fields).collect::<Vec<_>>(),
    )?;
    receipt(
        "open_widen_ids",
        &reviews
            .iter()
            .filter(|r| {
                r.category == super::ReviewCategory::Widen && r.status == super::ReviewStatus::Open
            })
            .map(|r| r.id)
            .collect::<Vec<_>>(),
    )?;
    if apply {
        // Legacy unique indexes reject multiple replacement documents without an _order field.
        for task in &tasks {
            store.save_task(task).await?;
            receipt("imported_followups", &task.followups)?;
        }
        for &name in LEGACY_ORDERED {
            if names.iter().any(|existing| existing == name)
                && has_legacy_order_index(store, name).await?
            {
                store.collection(name).drop_index("_order_1").await?;
            }
        }
        for &name in COLLECTIONS {
            convert_collection(store, name, true).await?;
        }
        let imports_state = mind_state.is_some();
        store
            .collection("_counters")
            .update_one(
                doc! { "_id": "review_id" },
                doc! { "$max": { "seq": max_id } },
            )
            .upsert(true)
            .await?;
        if let Some(mut fields) = mind_state {
            fields.remove("_id");
            store
                .collection("kv")
                .update_one(
                    doc! { "_id": MIND_STATE_KEY },
                    doc! { "$setOnInsert": fields },
                )
                .upsert(true)
                .await?;
        }
        store.init().await?;
        store.collection("_store_counters").drop().await?;
        ensure!(
            graph == episode_graph(store).await?,
            "episode graph verification failed"
        );
        for task in &tasks {
            let saved = store
                .task(&task.id)
                .await?
                .context("missing imported task")?;
            ensure!(
                to_bson_doc(&saved, None)? == to_bson_doc(task, None)?,
                "task verification failed"
            );
        }
        let (after, remaining) = review_items(store).await?;
        let removed_reviews = duplicates
            .checked_sub(remaining)
            .context("unexpected duplicate reviews")?;
        for (name, before) in physical {
            let removed = if name == "reviews" {
                removed_reviews
            } else {
                0
            };
            let added = u64::from(name == "kv" && imports_state);
            let count = store.collection(name).count_documents(doc! {}).await?;
            ensure!(
                count.checked_add(removed) == before.checked_add(added),
                "physical document count changed in {name}"
            );
        }
        ensure!(
            reviews
                .iter()
                .map(review_fields)
                .eq(after.iter().map(review_fields)),
            "review verification failed"
        );
        println!("BSON migration applied");
    }
    Ok(needed)
}

async fn convert_collection(store: &MongoStore, name: &str, apply: bool) -> Result<u64> {
    let collection = store.collection(name);
    let raw = store.raw(name);
    let mut cursor = raw
        .find(doc! { "record": { "$type": "string" } })
        .sort(doc! { "_id": 1 })
        .await?;
    let mut count = 0;
    while cursor.advance().await? {
        let legacy = cursor.deserialize_current()?.to_document()?;
        let old_id = legacy
            .get("_id")
            .context("legacy document is missing _id")?;
        let converted = convert(name, &legacy)
            .with_context(|| format!("converting legacy {name} document {old_id}"))?;
        let new_id = converted
            .get("_id")
            .context("converted document is missing _id")?;
        let old_key = doc! { "_id": old_id };
        if old_id == new_id {
            if apply {
                collection.replace_one(old_key, converted).await?;
            }
        } else {
            // Write the normalized key first. An interrupted run can find and verify that copy.
            let existing = raw.find_one(doc! { "_id": new_id }).await?;
            if let Some(existing) = existing {
                ensure!(
                    existing.to_document()? == converted,
                    "conflicting {name} document at {new_id}"
                );
            } else if apply {
                collection.insert_one(converted).await?;
            }
            if apply {
                collection.delete_one(old_key).await?;
            }
        }
        count += 1;
    }
    Ok(count)
}

fn convert(name: &str, legacy: &Document) -> Result<Document> {
    let id = legacy
        .get("_id")
        .context("legacy document is missing _id")?;
    let record = legacy.get_str("record")?;
    fn append<T: DeserializeOwned + serde::Serialize>(record: &str, id: &Bson) -> Result<Document> {
        to_bson_doc(&serde_json::from_str::<T>(record)?, Some(id.clone()))
    }
    match name {
        "messages" => append::<MessageRecord>(record, id),
        "model_calls" => append::<ModelCallRecord>(record, id),
        "episodes" => append::<Episode>(record, id),
        "audit" => append::<AuditRecord>(record, id),
        "persons" => {
            let person: Person = serde_json::from_str(record)?;
            to_bson_doc(&person, Some(person.person_id.as_str().into()))
        }
        "reviews" => review_doc(&serde_json::from_str(record)?),
        "kv" => kv_doc(
            id.as_str().context("legacy KV key must be a string")?,
            &serde_json::from_str(record)?,
        ),
        "media" => {
            let media: MediaRecord = serde_json::from_str(record)?;
            to_bson_doc(&media, Some(media.hash.as_str().into()))
        }
        "sticker_vectors" => {
            let vector: StickerVector = serde_json::from_str(record)?;
            to_bson_doc(&vector, Some(vector.hash.as_str().into()))
        }
        _ => bail!("unsupported legacy collection {name}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::store::mongo::bson_dt;
    use crate::store::tests::{
        audit, call, episode, json_payload, media, message, person, review, time, vector,
    };
    use mongodb::bson::oid::ObjectId;

    fn wrap(id: impl Into<Bson>, record: &impl serde::Serialize) -> Document {
        doc! { "_id": id.into(), "_order": 123_i64, "record": serde_json::to_string(record).unwrap() }
    }

    fn native(collection: &str, legacy: Document) -> Result<Document> {
        let converted = convert(collection, &legacy)?;
        assert!(!converted.contains_key("record"));
        assert!(!converted.contains_key("_order"));
        Ok(converted)
    }

    #[test]
    fn review_receipts_compare_timestamps_at_millisecond_precision() {
        let old = review().with_id(1);
        let mut new = old.clone();
        new.ts = super::super::truncate_ms(old.ts);
        assert!(review_fields(&old) == review_fields(&new));
        new.ts += chrono::Duration::milliseconds(1);
        assert!(review_fields(&old) != review_fields(&new));
    }

    #[test]
    fn followup_clock_uses_nearest_local_year_across_new_year() -> Result<()> {
        use chrono::{Local, TimeZone, Utc};
        for (created, date, expected) in [
            ((2026, 12, 31), "01-01", (2027, 1, 1)),
            ((2027, 1, 1), "12-31", (2026, 12, 31)),
        ] {
            let local = |(y, m, d)| {
                Local
                    .with_ymd_and_hms(y, m, d, 8, 10, 0)
                    .unwrap()
                    .with_timezone(&Utc)
            };
            let mut task: super::super::TaskRecord = serde_json::from_value(serde_json::json!({
                "id":"x","title":"x","kind":"research","status":"done","requester":"x","created":local(created),"updated":time()
            }))?;
            import_followups(
                &mut task,
                &format!("- {date} 08:10 补充（qq / chat / 1）：x\n"),
                &[],
            )?;
            assert_eq!(task.followups[0].ts, local(expected));
        }
        Ok(())
    }

    #[test]
    fn ambiguous_followup_receipts_stay_pending() -> Result<()> {
        let mut task: super::super::TaskRecord = serde_json::from_value(serde_json::json!({
            "id":"old", "title":"fixture", "kind":"research", "status":"done",
            "requester":"owner", "created":time(), "updated":time()
        }))?;
        let text = "unattributed\n- 11-01 08:10 补充（qq / chat / 1）：多字节\n";
        let mut receipt = review().with_id(1);
        receipt.category = super::super::ReviewCategory::Verify;
        receipt.payload = serde_json::json!({"task_id":"old", "reviewed_followups_bytes":text.len()-2, "work_round":1});
        assert!(import_followups(&mut task, text, &[receipt])?);
        assert_eq!(task.unconsumed_followups().len(), 2);
        assert!(!import_followups(&mut task, text, &[])?);
        assert!(import_followups(&mut task, "changed", &[]).is_err());
        Ok(())
    }

    #[tokio::test]
    #[ignore = "requires isolated AGLI_TEST_MONGO_URL"]
    async fn legacy_release_roundtrip() -> Result<()> {
        use crate::config::MongoCfg;
        use crate::store::{ReviewCategory, ReviewStatus, Store, StoreBackend};
        use std::sync::Arc;
        let url = std::env::var("AGLI_TEST_MONGO_URL")?;
        let port: u16 = url
            .strip_prefix("mongodb://127.0.0.1:")
            .context("expected loopback port")?
            .parse()?;
        ensure!(port != 27017 && port != 0, "use isolated mongod");
        let cfg = MongoCfg {
            url: Some(url),
            database: format!("test_{}", ObjectId::new()),
            ..Default::default()
        };
        let mongo = MongoStore::connect(&cfg).await?;
        let root = PathBuf::from("target").join(&cfg.database);
        let dir = root.join("tasks/old");
        std::fs::create_dir_all(&dir)?;
        let first = "- 11-01 08:10 补充（qq / chat / 1）：方案 A\n第二行\n";
        let second = "- 11-01 08:11 补充（qq / chat / 无消息编号）：方案 B\n";
        std::fs::write(dir.join("followups.md"), format!("{first}{second}"))?;
        std::fs::write(
            root.join("board.yaml"),
            "tasks: [{id: old, title: t, kind: research, status: active, requester: owner, created: '2026-11-01T00:00:00Z', updated: '2026-11-02T00:00:00Z'}]",
        )?;
        let original = episode();
        let mut summary = episode();
        summary.id = "archive".into();
        summary.sources.push(original.id.clone());
        for (i, (id, ep)) in [
            (Bson::ObjectId(ObjectId::new()), &original),
            (Bson::String(summary.id.clone()), &summary),
        ]
        .into_iter()
        .enumerate()
        {
            let mut doc = wrap(id, ep);
            doc.insert("_order", i as i64 + 1);
            doc.insert("ns", ep.ns.to_string());
            mongo.collection("episodes").insert_one(doc).await?;
        }
        let expected_active = [summary.id.clone()];
        let mut old_reviews = Vec::new();
        for (i, (category, status)) in [
            (ReviewCategory::Widen, ReviewStatus::Open),
            (ReviewCategory::Act, ReviewStatus::Approved),
            (ReviewCategory::Verify, ReviewStatus::Closed),
            (ReviewCategory::Evolve, ReviewStatus::Rejected),
        ]
        .into_iter()
        .enumerate()
        {
            let mut item = review().with_id(i as u64 + 1);
            item.category = category;
            item.status = status;
            if category == ReviewCategory::Verify {
                item.payload = serde_json::json!({"task_id":"old", "reviewed_followups_bytes": first.len(), "work_round":2});
            }
            let mut doc = wrap(item.id.to_string(), &item);
            doc.insert("_order", i as i64 + 3);
            mongo.collection("reviews").insert_one(doc).await?;
            old_reviews.push(item);
        }
        for name in ["messages", "episodes", "reviews"] {
            mongo
                .collection(name)
                .create_index(
                    mongodb::IndexModel::builder()
                        .keys(doc! {"_order":1})
                        .options(
                            mongodb::options::IndexOptions::builder()
                                .unique(true)
                                .build(),
                        )
                        .build(),
                )
                .await?;
        }
        let backup = root.join("backup");
        super::super::snapshot::backup(&mongo, &backup).await?;
        assert!(migrate(&mongo, &root, &root, false).await?);
        assert!(mongo.tasks().await?.is_empty());
        for _ in 0..2 {
            migrate(&mongo, &root, &root, true).await?;
            assert!(!migrate(&mongo, &root, &root, false).await?);
            let store = Store(Arc::new(StoreBackend::Mongo(mongo.clone())));
            assert_eq!(
                store
                    .episodes()
                    .await?
                    .iter()
                    .map(|e| e.id.clone())
                    .collect::<Vec<_>>(),
                expected_active
            );
            assert_eq!(store.all_episodes().await?.len(), 2);
            let task = store.task("old").await?.unwrap();
            assert_eq!(task.followups.len(), 2);
            assert_eq!(task.followups[0].consumed_round, Some(2));
            assert_eq!(task.followups[0].body, "方案 A\n第二行");
            assert_eq!(task.unconsumed_followups()[0].body, "方案 B");
            assert_eq!(
                serde_json::to_value(store.reviews().await?)?,
                serde_json::to_value(&old_reviews)?
            );
        }
        super::super::snapshot::restore(&mongo, &backup, true).await?;
        assert!(migrate(&mongo, &root, &root, false).await?);
        // These records differ only in source bytes lost during typed normalization.
        let item = &old_reviews[0];
        let mut duplicate = wrap("duplicate", item);
        duplicate.insert("_order", 7_i64);
        let json = duplicate.get_str("record")?.to_owned();
        duplicate.insert("record", format!("{json} "));
        mongo.collection("reviews").insert_one(duplicate).await?;
        assert!(
            migrate(&mongo, &root, &root, false)
                .await
                .unwrap_err()
                .to_string()
                .contains("conflicting review IDs")
        );
        mongo
            .collection("reviews")
            .update_one(doc! {"_id":"duplicate"}, doc! {"$set":{"record": json}})
            .await?;
        migrate(&mongo, &root, &root, true).await?;
        assert_eq!(
            mongo.collection("reviews").count_documents(doc! {}).await?,
            old_reviews.len() as u64
        );

        // Two physical media rows collapse to the same hash; post-conversion counting detects loss.
        mongo
            .collection("media")
            .insert_many([wrap("one", &media()), wrap("two", &media())])
            .await?;
        assert!(
            migrate(&mongo, &root, &root, true)
                .await
                .unwrap_err()
                .to_string()
                .contains("physical document count")
        );
        mongo
            .collection("media")
            .create_index(
                mongodb::IndexModel::builder()
                    .keys(doc! {"fixture_key":1})
                    .build(),
            )
            .await?;
        mongo
            .db
            .run_command(
                doc! {"collMod":"media","index":{"name":"fixture_key_1","prepareUnique":true}},
            )
            .await?;
        let error = super::super::snapshot::backup(&mongo, &root.join("unsupported-index"))
            .await
            .unwrap_err();
        assert!(
            error
                .to_string()
                .contains("unrepresented listIndexes field")
        );
        mongo.db.drop().await?;
        Ok(())
    }

    #[test]
    fn migrates_append_only_records_with_original_ids() -> Result<()> {
        let id = ObjectId::new();
        let doc = native("messages", wrap(id, &message("group/qq:7", "text", time())))?;
        assert_eq!(doc.get_object_id("_id")?, id);
        assert_eq!(doc.get_datetime("ts")?, &bson_dt(time()));
        assert_eq!(doc.get_str("ns")?, "group/qq:7");
        assert_eq!(doc.get_str("text")?, "text");

        let mut legacy = serde_json::to_value(episode())?;
        legacy["sources"] = serde_json::json!(["old"]);
        let doc = native("episodes", wrap(id, &legacy))?;
        assert_eq!(doc.get_object_id("_id")?, id);
        assert_eq!(doc.get_datetime("ts")?, &bson_dt(time()));
        assert_eq!(doc.get_array("sources")?, &[Bson::String("old".into())]);

        let doc = native("model_calls", wrap(id, &call(time(), 0.5)))?;
        assert_eq!(doc.get_datetime("ts")?, &bson_dt(time()));
        assert_eq!(doc.get_f64("cost_usd")?, 0.5);
        assert_eq!(doc.get_str("model_id")?, "model");

        let doc = native("audit", wrap(id, &audit()))?;
        assert_eq!(doc.get_datetime("ts")?, &bson_dt(time()));
        assert_eq!(doc.get_str("outcome")?, "sent");
        Ok(())
    }

    #[test]
    fn migrates_keyed_records_and_preserves_json_values() -> Result<()> {
        let doc = native("persons", wrap("legacy", &person()))?;
        assert_eq!(doc.get_str("_id")?, "qq:8");
        assert_eq!(doc.get_datetime("last_update")?, &bson_dt(time()));
        assert_eq!(
            doc.get_array("facts")?[0]
                .as_document()
                .unwrap()
                .get_datetime("ts")?,
            &bson_dt(time())
        );

        let doc = native("reviews", wrap("42", &review().with_id(42)))?;
        assert_eq!(doc.get_i64("_id")?, 42);
        assert_eq!(doc.get_i64("id")?, 42);
        assert!(doc.get_document("payload")?.contains_key("$date"));

        let doc = native("kv", wrap("key", &json_payload()))?;
        assert_eq!(doc.len(), 2);
        assert_eq!(doc, kv_doc("key", &json_payload())?);

        let doc = native("media", wrap("legacy", &media()))?;
        assert_eq!(doc.get_str("_id")?, "hash");
        assert_eq!(doc.get_datetime("first_seen")?, &bson_dt(time()));
        assert_eq!(doc.get_datetime("last_seen")?, &bson_dt(time()));
        assert!(matches!(doc.get("last_sent"), Some(Bson::Null)));

        let doc = native("sticker_vectors", wrap("legacy", &vector()))?;
        assert_eq!(doc.get_str("_id")?, "hash");
        assert_eq!(doc.get_str("model_id")?, "model");
        Ok(())
    }
}
