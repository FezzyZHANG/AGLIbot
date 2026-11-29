use std::process::Command;

#[test]
fn empty_root_identifies_all_rehearsal_capabilities() {
    let root = std::env::temp_dir().join(mongodb::bson::oid::ObjectId::new().to_hex());
    std::fs::create_dir(&root).unwrap();
    let out = Command::new(env!("CARGO_BIN_EXE_aglibot"))
        .args(["migrate-bson", "--help"])
        .env("AGLI_ROOT", &root)
        .current_dir(&root)
        .output()
        .unwrap();
    std::fs::remove_dir(root).unwrap();
    assert!(out.status.success());
    for capability in ["--preflight", "--copy-to-empty", "rehearse-startup"] {
        assert!(String::from_utf8_lossy(&out.stdout).contains(capability));
    }
}

#[test]
fn maintenance_rejects_reserved_databases_before_connecting() {
    for database in ["admin", "config", "local"] {
        for mode in [
            "--apply",
            "--preflight",
            "--dry-run",
            "--legacy-check",
            "--backup",
            "--restore",
            "--copy-to-empty",
            "--check-rehearsal-layout",
        ] {
            let mut cmd = Command::new(env!("CARGO_BIN_EXE_aglibot"));
            cmd.args(["migrate-bson", mode])
                .env("AGLI_ROOT", env!("CARGO_MANIFEST_DIR"))
                .env("MONGO_DATABASE", database)
                .env("MONGO_URL", "invalid");
            if matches!(mode, "--backup" | "--restore" | "--copy-to-empty") {
                cmd.arg("unused");
            }
            let out = cmd.output().unwrap();
            assert!(!out.status.success());
            assert!(String::from_utf8_lossy(&out.stderr).contains("reserved database"));
        }
    }
}

#[test]
fn rehearsal_layout_checks_each_resolved_directory() {
    let src = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("config");
    let root = std::env::temp_dir().join(mongodb::bson::oid::ObjectId::new().to_hex());
    let dest = root.join("config");
    std::fs::create_dir_all(&dest).unwrap();
    for entry in std::fs::read_dir(src).unwrap() {
        let entry = entry.unwrap();
        if entry.file_type().unwrap().is_file() {
            std::fs::copy(entry.path(), dest.join(entry.file_name())).unwrap();
        }
    }
    let path = dest.join("runtime.yaml");
    let original = std::fs::read_to_string(&path).unwrap();
    for key in ["", "data_dir", "work_dir", "mind_dir"] {
        let mut yaml: serde_yaml::Value = serde_yaml::from_str(&original).unwrap();
        if !key.is_empty() {
            yaml[key] = "alternate".into();
        }
        std::fs::write(&path, serde_yaml::to_string(&yaml).unwrap()).unwrap();
        let out = Command::new(env!("CARGO_BIN_EXE_aglibot"))
            .args(["migrate-bson", "--check-rehearsal-layout"])
            .env("AGLI_ROOT", &root)
            .env("MONGO_DATABASE", "fixture")
            .env("MONGO_URL", "invalid")
            .env_remove("AGLI_EXPECT_DATABASE")
            .output()
            .unwrap();
        assert_eq!(out.status.success(), key.is_empty());
        if !key.is_empty() {
            assert!(
                String::from_utf8_lossy(&out.stderr)
                    .contains("unsupported rehearsal directory layout")
            );
        }
    }
    std::fs::remove_dir_all(root).unwrap();
}
