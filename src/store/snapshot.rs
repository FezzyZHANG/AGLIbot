//! Offline backup for ordinary AGLI MongoDB collections. One raw BSON stream per collection.
use anyhow::{Context, Result, ensure};
use futures_util::TryStreamExt;
use mongodb::{
    IndexModel,
    bson::{self, doc, raw::RawDocumentBuf},
    results::CollectionType,
};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{
    fs::{self, File},
    io::{BufRead, BufReader, Read, Write},
    path::Path,
};

use super::mongo::MongoStore;

#[derive(Serialize, Deserialize)]
struct Entry {
    name: String,
    count: i64,
    digest: String,
    indexes: Vec<IndexModel>,
}

#[derive(Serialize, Deserialize)]
struct Manifest {
    hosts: Vec<String>,
    database: String,
    collections: Vec<Entry>,
}

fn stream_path(dir: &Path, n: usize) -> std::path::PathBuf {
    dir.join(format!("{n}.bson"))
}

async fn scan(
    store: &MongoStore,
    name: &str,
    mut file: Option<&mut File>,
) -> Result<(i64, String)> {
    let mut cursor = store.raw(name).find(doc! {}).sort(doc! {"_id": 1}).await?;
    let mut hash = Sha256::new();
    let mut count = 0;
    while cursor.advance().await? {
        let bytes = cursor.current().as_bytes();
        if let Some(dest) = &mut file {
            dest.write_all(bytes)?;
        }
        hash.update(bytes);
        count += 1;
    }
    Ok((count, format!("{:x}", hash.finalize())))
}

fn checked_index(raw: bson::Document) -> Result<IndexModel> {
    let model: IndexModel = bson::from_document(raw.clone())?;
    ensure!(
        bson::to_document(&model)? == raw,
        "unrepresented listIndexes field"
    );
    Ok(model)
}

fn write_synced(path: &Path, bytes: &[u8]) -> Result<()> {
    let mut file = File::create(path)?;
    file.write_all(bytes)?;
    file.sync_all()?;
    Ok(())
}

pub(super) async fn backup(store: &MongoStore, dir: &Path) -> Result<()> {
    fs::create_dir(dir)?;
    let mut entries = Vec::new();
    let mut specs = store.db.list_collections().await?;
    while let Some(spec) = specs.try_next().await? {
        ensure!(
            spec.collection_type == CollectionType::Collection
                && bson::to_document(&spec.options)?.is_empty(),
            "snapshot requires ordinary collections with default options"
        );
        let mut cursor = store
            .db
            .run_cursor_command(doc! {"listIndexes": &spec.name})
            .await?;
        let mut indexes = Vec::new();
        while let Some(raw) = cursor.try_next().await? {
            indexes.push(checked_index(raw)?);
        }
        let mut file = File::create(stream_path(dir, entries.len()))?;
        let (count, digest) = scan(store, &spec.name, Some(&mut file)).await?;
        file.sync_all()?;
        entries.push(Entry {
            name: spec.name,
            count,
            digest,
            indexes,
        });
    }
    let manifest = Manifest {
        hosts: store.hosts.clone(),
        database: store.db.name().into(),
        collections: entries,
    };
    let bytes = bson::to_vec(&manifest)?;
    write_synced(&dir.join("manifest.bson"), &bytes)?;
    write_synced(
        &dir.join("manifest.sha256"),
        format!("{:x}", Sha256::digest(bytes)).as_bytes(),
    )?;
    verify_files(dir)?;
    verify_database(store, &manifest).await
}

fn next_doc(reader: &mut BufReader<File>) -> Result<Option<RawDocumentBuf>> {
    if reader.fill_buf()?.is_empty() {
        return Ok(None);
    }
    let mut header = [0; 4];
    reader.read_exact(&mut header)?;
    let size = i32::from_le_bytes(header);
    ensure!((5..=16 * 1024 * 1024).contains(&size), "invalid BSON size");
    let mut bytes = vec![0; size as usize];
    bytes[..4].copy_from_slice(&header);
    reader.read_exact(&mut bytes[4..])?;
    Ok(Some(RawDocumentBuf::from_bytes(bytes)?))
}

fn verify_files(dir: &Path) -> Result<Manifest> {
    let bytes = fs::read(dir.join("manifest.bson"))?;
    ensure!(
        format!("{:x}", Sha256::digest(&bytes)) == fs::read_to_string(dir.join("manifest.sha256"))?,
        "manifest checksum mismatch"
    );
    let manifest: Manifest = bson::from_slice(&bytes)?;
    for (n, entry) in manifest.collections.iter().enumerate() {
        let mut reader = BufReader::new(File::open(stream_path(dir, n))?);
        let mut hash = Sha256::new();
        let mut count = 0;
        while let Some(raw) = next_doc(&mut reader)? {
            hash.update(raw.as_bytes());
            count += 1;
        }
        ensure!(
            entry.count == count && entry.digest == format!("{:x}", hash.finalize()),
            "snapshot checksum mismatch"
        );
    }
    Ok(manifest)
}

async fn verify_database(store: &MongoStore, manifest: &Manifest) -> Result<()> {
    let names = store.db.list_collection_names().await?;
    ensure!(
        names.len() == manifest.collections.len(),
        "collection count mismatch"
    );
    for entry in &manifest.collections {
        ensure!(names.contains(&entry.name), "missing collection");
        let (count, digest) = scan(store, &entry.name, None).await?;
        ensure!(
            count == entry.count && digest == entry.digest,
            "database checksum mismatch"
        );
        let indexes: Vec<_> = store
            .collection(&entry.name)
            .list_indexes()
            .await?
            .try_collect()
            .await?;
        ensure!(
            bson::to_bson(&indexes)? == bson::to_bson(&entry.indexes)?,
            "index mismatch"
        );
        println!("{} {count} {digest}", entry.name);
    }
    Ok(())
}

pub(super) async fn restore(store: &MongoStore, dir: &Path, replace: bool) -> Result<()> {
    let manifest = verify_files(dir)?;
    let names = store.db.list_collection_names().await?;
    if replace {
        ensure!(
            store.db.name() == manifest.database && store.hosts == manifest.hosts,
            "backup server or database mismatch"
        );
        for name in names {
            store.collection(&name).drop().await?;
        }
    } else {
        ensure!(names.is_empty(), "copy requires empty destination");
    }
    for (n, entry) in manifest.collections.iter().enumerate() {
        store.db.create_collection(&entry.name).await?;
        let coll = store.raw(&entry.name);
        let mut reader = BufReader::new(File::open(stream_path(dir, n))?);
        while let Some(raw) = next_doc(&mut reader)? {
            coll.insert_one(raw).await.context("restoring BSON")?;
        }
        for index in &entry.indexes {
            if index.keys != doc! {"_id": 1} {
                coll.create_index(index.clone()).await?;
            }
        }
    }
    verify_database(store, &manifest).await
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn unknown_index_fields_are_rejected() {
        let mut index = doc! {"v":2, "key":{"n":1}, "name":"n_1"};
        assert!(checked_index(index.clone()).is_ok());
        index.insert("prepareUnique", true);
        assert!(checked_index(index).is_err());
    }
}
