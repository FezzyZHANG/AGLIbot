# 发布迁移字面量清单

本清单以 c4c4c9d 为基线。表中行号对应本分支交付源码。相同用途的值共用解释，末节按文件列出实际出现位置，包括改动行沿用的名称、格式串、测试数据和错误文案。

| 值与位置 | 用途和归属 |
|---|---|
| `0`、`3`、`1`，migrate.rs、deploy.ps1、rehearse-migration.ps1 | CLI 退出协议。0 就绪或操作成功，3 仅用于只读预检发现待迁移，1 为 Rust 主程序错误。PowerShell 逐次检查。 |
| `migrate-bson`、`--help`、`--preflight`、`--dry-run`、`--apply`、`--backup`、`--restore`、`--copy-to-empty`、`--legacy-check`、`rehearse-startup`、`stickers-recaption`、`import-jsonl`、`stickers-web`，main.rs 与 migrate.rs | 用户和部署脚本共享的命令行协议。两个退役命令分别提示旧版导入路径及独立贴纸程序。 |
| `sources`、`id`、`reviewed_followups_bytes`、`work_round`、`task_id`、`record`、`_id`、`_order_1`、`_counters`、`_store_counters`、`tasks`、`episodes`、`reviews`、`kv` | 源自 590a346 或目标 BSON 的持久化名称。旧记录、归档图和索引探测依赖这些名字。迁移遍历表沿用 migrate.rs 的 COLLECTIONS 与 LEGACY_ORDERED；数据库备份另行枚举全部集合。 |
| `legacy_followups_sha256`、`hosts`、`database`、`collections`、`name`、`count`、`digest`、`indexes` | TaskRecord 的永久导入收据和本版二进制备份清单字段，serde 采用字段名。SHA-256 确认旧文件未发生变化，主机列表和库名限制覆盖恢复的目标。 |
| `board.yaml`、`tasks/<id>/followups.md`、`state/state.json`、`- `、` 补充（`、`）：`、` / `、`无消息编号`、LF、CR | 旧写入器的文件和文本协议。保留多行正文，以 UTF-8 字节计算边界。不认识的记录保留原文、未处理；空平台与聊天 ID 表示来源未知。 |
| `2000`、`%Y-%m-%d %H:%M`，followups.rs | 闰年仅用于验证旧月日格式，包括 2 月 29 日。旧记录没有年份，导入时间取任务的 updated。轮次必须大于 0，消费边界必须与完整条目一致。 |
| `<n>.bson`、`manifest.bson`、`manifest.sha256`、`_id: 1`、SHA-256、4 字节小端长度、5 到 16 × 1024 × 1024 字节 | 备份格式与 BSON 长度规则。文件使用序号以支持任意集合名。集合名保存在清单，按 Mongo 主键排序计算原始字节摘要。admin、local、config 是禁止恢复覆盖的系统库。 |
| `episode_graph`、`active_episode_ids`、`review_fields`、`open_widen_ids`、`imported_followups` | 彩排回执的固定名称。计数和摘要从本次数据计算。业务代码没有硬编码 698、2 或 47 等线上数量。 |
| `AGLI_ROOT`、`AGLI_SOURCE`、`AGLI_LOG_FILE`、`AGLI_EXPECT_DATABASE`、`MONGO_DATABASE`、`RUST_LOG=info`、`rehearsal_`、GUID 的 N 格式 | 运行时根、源目录、日志和副本数据库身份。库名由调用者或随机 ID 决定。临时运行时及独立启动入口都校验副本。 |
| `.env`、`config`、`mind`、`work`、`data/state`、`config/channels.yaml`、`TELEGRAM_BOT_TOKEN`、`ONEBOT_URL`、`ONEBOT_TOKEN`、`poll_timeout_s: 30`、`enabled: false` | 彩排采用 brief 给出的标准根布局。30 是满足 Telegram 配置结构的秒数，渠道未启动；QQ 指定关闭。复制文件仅在选择的私有目录中使用。 |
| `data/release.json`、`data/releases/<commit>`、`runtime.json`、`data/logs/current.json`、`data/logs/stickers-web.json`、`aglibot.exe`、`stickers-web.exe`、`cmd.exe`、`manual`、`exe_sha256`、`stickers_web_exe`、`stickers_web_sha256` | 既有 Windows 发布、PID 和指针协议。新增 launcher_pid 关联 WMI 的 ParentProcessId，以同一启动器和映像核对最终服务 PID。GUID 区分不同启动的日志，以及同一提交不同的构建映像。 |
| `deploy.lock`、`deploy-backups/<GUID>`、`maintenance.exe`、`previous.json`、`candidate.json`、`database`、`complete`、`.previous` | 本版恢复目录协议。complete 表示磁盘校验及对源库的复核已完成，previous.json 保存切换前指针，.previous 是原子替换的临时副本。 |
| `main`、`%TEMP%/aglibot-deploy-<GUID>`、`target/deploy/<commit>`、`Cargo.toml`、`target/debug/aglibot.exe`、`src/store/migrate.rs`、`"--preflight"`、Cargo metadata 格式 1、target kind bin | 构建默认目标、缓存、旧布局和预检能力识别。查看目标源码避免误向旧程序发送会被当作正常启动的命令。Cargo 和 Git 标志属于工具协议。 |
| `AGLI is up`、`127.0.0.1`、`/`、HTTP 200、`Listen` | bot 日志约定和贴纸页本地就绪协议。端口取该运行时记录，首次启动沿用原脚本的 8790 默认参数。 |
| `90` 秒、`1..3600` 秒、`200` 毫秒、`30000` 毫秒 | 每项就绪检查的默认超时和允许范围，可通过 ReadyTimeoutSeconds 调整；200 毫秒轮询与 30 秒退场等待沿用启动器的数量级。两个既有启动器各最多探测子进程 50 次，每次间隔 200 毫秒。其后就绪检查按时间上限轮询。 |
| `AGLI_TEST_MONGO_URL`、`mongodb://127.0.0.1:`、`0`、`27017`、`test_<ObjectId>`、`target`、合成 ID、时间、消息、审查与目录名 | 仅测试。新 Mongo 测试显式要求独立的非零回环端口，拒绝 27017。所有业务断言与条数仅描述夹具。 |

## 源码逐行索引

各表采用源码字面形式；同一行相同值只列一次。操作系统/API 名称、正则、格式串、诊断文案属于对应调用的协议或本地呈现，业务配置值的归属见上表。


### ops/deploy.ps1

| 行 | 值 | 归属 |
|---:|---|---|
| 7 | <code>1</code> · <code>3600</code> · <code>90</code> | Windows 运维接口或本地诊断 |
| 20 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> · <code>'runtime.json'</code> | Windows 运维接口或本地诊断 |
| 23 | <code>'release-transaction.ps1'</code> | Windows 运维接口或本地诊断 |
| 24 | <code>'data'</code> | Windows 运维接口或本地诊断 |
| 25 | <code>'deploy-backups'</code> | Windows 运维接口或本地诊断 |
| 26 | <code>-ItemType</code> · <code>-Force</code> · <code>-Path</code> | Windows 运维接口或本地诊断 |
| 27 | <code>'release.json'</code> | Windows 运维接口或本地诊断 |
| 28 | <code>'deploy.lock'</code> · <code>'OpenOrCreate'</code> · <code>'ReadWrite'</code> · <code>'None'</code> | Windows 运维接口或本地诊断 |
| 29 | <code>$env:AGLI_ROOT</code> | Windows 运维接口或本地诊断 |
| 31 | <code>$env:AGLI_ROOT</code> | Windows 运维接口或本地诊断 |
| 35 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 36 | <code>-ne</code> · <code>'checkpoint outside this runtime'</code> | Windows 运维接口或本地诊断 |
| 37 | <code>'maintenance.exe'</code> | Windows 运维接口或本地诊断 |
| 38 | <code>-not</code> · <code>-LiteralPath</code> · <code>'complete'</code> · <code>'incomplete checkpoint'</code> | Windows 运维接口或本地诊断 |
| 42 | <code>-C</code> · <code>--verify</code> · <code>"$Commit^{commit}"</code> | Windows 运维接口或本地诊断 |
| 43 | <code>-ne</code> · <code>0</code> · <code>"unknown commit $Commit"</code> | Windows 运维接口或本地诊断 |
| 44 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 45 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 46 | <code>-ne</code> | Windows 运维接口或本地诊断 |
| 47 | <code>-C</code> · <code>--is-ancestor</code> | Windows 运维接口或本地诊断 |
| 48 | <code>-ne</code> · <code>0</code> · <code>-and</code> · <code>-not</code> | Windows 运维接口或本地诊断 |
| 49 | <code>"$Commit ($target) does not contain the running release $($cur.commit) ($($cur.origin)); merge it first or pass -Force"</code> | Windows 运维接口或本地诊断 |
| 54 | <code>$env:TEMP</code> · <code>"aglibot-deploy-"</code> | Windows 运维接口或本地诊断 |
| 55 | <code>-C</code> · <code>-q</code> · <code>--detach</code> | Windows 运维接口或本地诊断 |
| 56 | <code>-ne</code> · <code>0</code> · <code>'worktree add failed'</code> | Windows 运维接口或本地诊断 |
| 58 | <code>"target\deploy\$target"</code> | Windows 运维接口或本地诊断 |
| 61 | <code>--no-deps</code> · <code>--format-version</code> · <code>1</code> | Windows 运维接口或本地诊断 |
| 62 | <code>-ne</code> · <code>0</code> · <code>'cargo metadata failed'</code> | Windows 运维接口或本地诊断 |
| 63 | <code>-contains</code> · <code>'bin'</code> | Windows 运维接口或本地诊断 |
| 64 | <code>'stickers-web'</code> · <code>-in</code> | Windows 运维接口或本地诊断 |
| 65 | <code>--locked</code> · <code>--offline</code> · <code>--release</code> · <code>--bins</code> · <code>--target-dir</code> · <code>-Last</code> · <code>3</code> | Windows 运维接口或本地诊断 |
| 66 | <code>-ne</code> · <code>0</code> · <code>'release build failed'</code> | Windows 运维接口或本地诊断 |
| 68 | <code>"releases\$target"</code> | Windows 运维接口或本地诊断 |
| 69 | <code>-ItemType</code> · <code>-Force</code> · <code>-Path</code> | Windows 运维接口或本地诊断 |
| 71 | <code>"release\$($bin.name).exe"</code> | Windows 运维接口或本地诊断 |
| 72 | <code>"$($bin.name).exe"</code> | Windows 运维接口或本地诊断 |
| 73 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 74 | <code>-ne</code> | Windows 运维接口或本地诊断 |
| 76 | <code>"releases\$target-"</code> | Windows 运维接口或本地诊断 |
| 77 | <code>-ItemType</code> · <code>-Path</code> | Windows 运维接口或本地诊断 |
| 83 | <code>"$($bin.name).exe"</code> | Windows 运维接口或本地诊断 |
| 84 | <code>-not</code> · <code>-LiteralPath</code> · <code>"release\$($bin.name).exe"</code> · <code>-Destination</code> | Windows 运维接口或本地诊断 |
| 86 | <code>'aglibot.exe'</code> | Windows 运维接口或本地诊断 |
| 87 | <code>'src\store\migrate.rs'</code> | Windows 运维接口或本地诊断 |
| 88 | <code>-not</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 89 | <code>-not</code> · <code>-and</code> · <code>-LiteralPath</code> · <code>-Pattern</code> · <code>'"--preflight"'</code> · <code>-SimpleMatch</code> · <code>-Quiet</code> | Windows 运维接口或本地诊断 |
| 90 | <code>--no-pager</code> · <code>--no-index</code> · <code>--stat</code> · <code>'config'</code> | Windows 运维接口或本地诊断 |
| 92 | <code>-C</code> · <code>--force</code> | Windows 运维接口或本地诊断 |
| 96 | <code>-not</code> | Windows 运维接口或本地诊断 |
| 97 | <code>-Parent</code> | Windows 运维接口或本地诊断 |
| 98 | <code>'target'</code> | Windows 运维接口或本地诊断 |
| 99 | <code>--locked</code> · <code>--offline</code> · <code>--manifest-path</code> · <code>'Cargo.toml'</code> · <code>--bin</code> · <code>--target-dir</code> · <code>-Last</code> · <code>3</code> | Windows 运维接口或本地诊断 |
| 100 | <code>-ne</code> · <code>0</code> · <code>'maintenance tool build failed'</code> | Windows 运维接口或本地诊断 |
| 101 | <code>'debug\aglibot.exe'</code> | Windows 运维接口或本地诊断 |
| 103 | <code>--legacy-check</code> | Windows 运维接口或本地诊断 |
| 104 | <code>--preflight</code> | Windows 运维接口或本地诊断 |
| 105 | <code>-notin</code> · <code>0</code> · <code>3</code> · <code>'schema preflight failed'</code> | Windows 运维接口或本地诊断 |
| 108 | <code>'manual'</code> · <code>'o'</code> | Windows 运维接口或本地诊断 |
| 110 | <code>'stickers-web.exe'</code> | Windows 运维接口或本地诊断 |
| 114 | <code>-ItemType</code> · <code>-Path</code> | Windows 运维接口或本地诊断 |
| 115 | <code>-LiteralPath</code> · <code>-Destination</code> · <code>'maintenance.exe'</code> | Windows 运维接口或本地诊断 |
| 116 | <code>-LiteralPath</code> · <code>-Destination</code> · <code>'previous.json'</code> | Windows 运维接口或本地诊断 |
| 117 | <code>'candidate.json'</code> | Windows 运维接口或本地诊断 |
| 119 | <code>"rollback checkpoint: $checkpoint"</code> | Windows 运维接口或本地诊断 |
| 123 | <code>--backup</code> · <code>'database'</code> | Windows 运维接口或本地诊断 |
| 124 | <code>'complete'</code> · <code>''</code> | Windows 运维接口或本地诊断 |
| 126 | <code>--legacy-check</code> | Windows 运维接口或本地诊断 |
| 127 | <code>--preflight</code> | Windows 运维接口或本地诊断 |
| 128 | <code>-eq</code> · <code>3</code> · <code>--apply</code> | Windows 运维接口或本地诊断 |
| 129 | <code>-ne</code> · <code>0</code> · <code>'offline preflight failed'</code> | Windows 运维接口或本地诊断 |
| 130 | <code>--preflight</code> | Windows 运维接口或本地诊断 |
| 137 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 142 | <code>$env:AGLI_ROOT</code> | Windows 运维接口或本地诊断 |
| 145 | <code>0</code> | Windows 运维接口或本地诊断 |


### ops/rehearse-migration.ps1

| 行 | 值 | 归属 |
|---:|---|---|
| 8 | <code>'Stop'</code> | Windows 运维接口或本地诊断 |
| 9 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 10 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 12 | <code>-LiteralPath</code> · <code>-or</code> · <code>'\'</code> · <code>'destination must be new and outside the source runtime'</code> | Windows 运维接口或本地诊断 |
| 13 | <code>'rehearsal_'</code> · <code>'N'</code> | Windows 运维接口或本地诊断 |
| 14 | <code>-eq</code> · <code>'copy database collision'</code> | Windows 运维接口或本地诊断 |
| 16 | <code>'AGLI_ROOT'</code> · <code>'AGLI_SOURCE'</code> · <code>'AGLI_LOG_FILE'</code> · <code>'MONGO_DATABASE'</code> · <code>'AGLI_EXPECT_DATABASE'</code> · <code>'RUST_LOG'</code> | Windows 运维接口或本地诊断 |
| 19 | <code>0</code> | Windows 运维接口或本地诊断 |
| 20 | <code>'Continue'</code> | Windows 运维接口或本地诊断 |
| 21 | <code>2</code> | Windows 运维接口或本地诊断 |
| 23 | <code>-notcontains</code> · <code>"operation failed ($code)"</code> | Windows 运维接口或本地诊断 |
| 25 | <code>-match</code> · <code>'^(\S+) (\d+) ([0-9a-f]{64})$'</code> | Windows 运维接口或本地诊断 |
| 26 | <code>"$($Matches[1]) $($Matches[2]) $($Matches[3])"</code> | Windows 运维接口或本地诊断 |
| 29 | <code>0</code> · <code>-eq</code> · <code>'rehearse-startup'</code> · <code>-and</code> · <code>-not</code> · <code>-match</code> · <code>'AGLI is up'</code> · <code>'readiness check failed'</code> | Windows 运维接口或本地诊断 |
| 31 | <code>-ItemType</code> · <code>-Path</code> | Windows 运维接口或本地诊断 |
| 34 | <code>$env:AGLI_ROOT</code> | Windows 运维接口或本地诊断 |
| 35 | <code>$env:AGLI_EXPECT_DATABASE</code> | Windows 运维接口或本地诊断 |
| 36 | <code>$env:MONGO_DATABASE</code> | Windows 运维接口或本地诊断 |
| 37 | <code>$env:AGLI_LOG_FILE</code> | Windows 运维接口或本地诊断 |
| 38 | <code>$env:RUST_LOG</code> · <code>'info'</code> | Windows 运维接口或本地诊断 |
| 39 | <code>'database'</code> | Windows 运维接口或本地诊断 |
| 40 | <code>'migrate-bson'</code> · <code>'--backup'</code> | Windows 运维接口或本地诊断 |
| 41 | <code>'config'</code> · <code>'mind'</code> · <code>'work'</code> | Windows 运维接口或本地诊断 |
| 42 | <code>-Recurse</code> · <code>-LiteralPath</code> · <code>-Destination</code> | Windows 运维接口或本地诊断 |
| 44 | <code>-ItemType</code> · <code>-Path</code> · <code>'data'</code> | Windows 运维接口或本地诊断 |
| 45 | <code>'data\state'</code> | Windows 运维接口或本地诊断 |
| 46 | <code>-LiteralPath</code> · <code>-Recurse</code> · <code>-Destination</code> | Windows 运维接口或本地诊断 |
| 48 | <code>'.env'</code> | Windows 运维接口或本地诊断 |
| 49 | <code>'.env'</code> | Windows 运维接口或本地诊断 |
| 50 | <code>'(?m)^[ \t]*(?:export[ \t]+)?(?:MONGO_DATABASE&#124;TELEGRAM_BOT_TOKEN&#124;ONEBOT_URL&#124;ONEBOT_TOKEN)[ \t]*=.*$'</code> · <code>''</code> | Windows 运维接口或本地诊断 |
| 51 | <code>"MONGO_DATABASE=$db"</code> | Windows 运维接口或本地诊断 |
| 52 | <code>'config\channels.yaml'</code> · <code>"telegram: { poll_timeout_s: 30 }`nqq: { enabled: false, url_env: ONEBOT_URL, token_env: ONEBOT_TOKEN }"</code> | Windows 运维接口或本地诊断 |
| 53 | <code>$env:AGLI_ROOT</code> | Windows 运维接口或本地诊断 |
| 54 | <code>$env:AGLI_SOURCE</code> | Windows 运维接口或本地诊断 |
| 55 | <code>$env:AGLI_EXPECT_DATABASE</code> | Windows 运维接口或本地诊断 |
| 56 | <code>$env:MONGO_DATABASE</code> | Windows 运维接口或本地诊断 |
| 57 | <code>'migrate-bson'</code> · <code>'--copy-to-empty'</code> | Windows 运维接口或本地诊断 |
| 58 | <code>'migrate-bson'</code> · <code>'--preflight'</code> · <code>0</code> · <code>3</code> | Windows 运维接口或本地诊断 |
| 59 | <code>'migrate-bson'</code> · <code>'--apply'</code> | Windows 运维接口或本地诊断 |
| 60 | <code>'migrate-bson'</code> · <code>'--preflight'</code> | Windows 运维接口或本地诊断 |
| 61 | <code>'rehearse-startup'</code> | Windows 运维接口或本地诊断 |
| 63 | <code>"rehearsal failed (exit $LASTEXITCODE)"</code> | Windows 运维接口或本地诊断 |


### ops/release-transaction.ps1

| 行 | 值 | 归属 |
|---:|---|---|
| 3 | <code>'\'</code> | Windows 运维接口或本地诊断 |
| 5 | <code>"cmd.exe /d /s /c `"set `"AGLI_ROOT=$rt`"&amp;&amp;"</code> | Windows 运维接口或本地诊断 |
| 6 | <code>-Filter</code> · <code>"Name='cmd.exe'"</code> | Windows 运维接口或本地诊断 |
| 7 | <code>-and</code> | Windows 运维接口或本地诊断 |
| 8 | <code>-match</code> · <code>'(aglibot&#124;stickers-web)\.exe"'</code> | Windows 运维接口或本地诊断 |
| 9 | <code>-Id</code> · <code>-ErrorAction</code> | Windows 运维接口或本地诊断 |
| 10 | <code>-and</code> · <code>-eq</code> · <code>'cmd'</code> | Windows 运维接口或本地诊断 |
| 11 | <code>-InputObject</code> · <code>-Confirm</code> | Windows 运维接口或本地诊断 |
| 12 | <code>-not</code> · <code>30000</code> · <code>'release launcher did not stop'</code> | Windows 运维接口或本地诊断 |
| 16 | <code>"Name='aglibot.exe' OR Name='stickers-web.exe'"</code> | Windows 运维接口或本地诊断 |
| 17 | <code>-Filter</code> | Windows 运维接口或本地诊断 |
| 18 | <code>-not</code> · <code>'writer image unavailable; cannot confirm quiescence'</code> | Windows 运维接口或本地诊断 |
| 19 | <code>-not</code> | Windows 运维接口或本地诊断 |
| 20 | <code>-Id</code> · <code>-ErrorAction</code> | Windows 运维接口或本地诊断 |
| 21 | <code>-and</code> · <code>-eq</code> | Windows 运维接口或本地诊断 |
| 22 | <code>-InputObject</code> · <code>-Confirm</code> | Windows 运维接口或本地诊断 |
| 23 | <code>-not</code> · <code>30000</code> · <code>'release writer did not stop'</code> | Windows 运维接口或本地诊断 |
| 26 | <code>'data\logs\current.json'</code> · <code>'data\logs\stickers-web.json'</code> | Windows 运维接口或本地诊断 |
| 28 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 29 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 30 | <code>-Filter</code> · <code>"($filter) AND ProcessId=$($old.pid)"</code> | Windows 运维接口或本地诊断 |
| 31 | <code>'recorded writer still running; stop it explicitly'</code> | Windows 运维接口或本地诊断 |
| 34 | <code>-Filter</code> | Windows 运维接口或本地诊断 |
| 35 | <code>-not</code> · <code>-or</code> | Windows 运维接口或本地诊断 |
| 36 | <code>'could not confirm writer shutdown'</code> | Windows 运维接口或本地诊断 |
| 40 | <code>"$pointer.$([Guid]::NewGuid())"</code> | Windows 运维接口或本地诊断 |
| 42 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 43 | <code>"$temp.previous"</code> | Windows 运维接口或本地诊断 |
| 44 | <code>"$temp.previous"</code> | Windows 运维接口或本地诊断 |
| 49 | <code>-Filter</code> · <code>"ParentProcessId=$($record.launcher_pid)"</code> | Windows 运维接口或本地诊断 |
| 50 | <code>-eq</code> · <code>-First</code> · <code>1</code> | Windows 运维接口或本地诊断 |
| 54 | <code>-ne</code> | Windows 运维接口或本地诊断 |
| 61 | <code>'start-bot.ps1'</code> · <code>-Runtime</code> | Windows 运维接口或本地诊断 |
| 62 | <code>'data\logs\current.json'</code> | Windows 运维接口或本地诊断 |
| 63 | <code>-Encoding</code> · <code>-LiteralPath</code> · <code>-Raw</code> | Windows 运维接口或本地诊断 |
| 67 | <code>-eq</code> · <code>-and</code> · <code>-LiteralPath</code> · <code>-Pattern</code> · <code>'AGLI is up'</code> · <code>-SimpleMatch</code> · <code>-Quiet</code> | Windows 运维接口或本地诊断 |
| 71 | <code>-ge</code> · <code>'bot readiness timeout'</code> | Windows 运维接口或本地诊断 |
| 72 | <code>-Milliseconds</code> · <code>200</code> | Windows 运维接口或本地诊断 |
| 75 | <code>'data\logs\stickers-web.json'</code> | Windows 运维接口或本地诊断 |
| 76 | <code>-LiteralPath</code> · <code>-Encoding</code> · <code>-Raw</code> | Windows 运维接口或本地诊断 |
| 77 | <code>'start-stickers-web.ps1'</code> | Windows 运维接口或本地诊断 |
| 78 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 80 | <code>-lt</code> | Windows 运维接口或本地诊断 |
| 82 | <code>-eq</code> · <code>-and</code> · <code>-State</code> · <code>-LocalPort</code> · <code>-OwningProcess</code> · <code>-ErrorAction</code> | Windows 运维接口或本地诊断 |
| 83 | <code>-UseBasicParsing</code> · <code>-Uri</code> · <code>"http://127.0.0.1:$($page.port)/"</code> · <code>-TimeoutSec</code> | Windows 运维接口或本地诊断 |
| 84 | <code>-eq</code> · <code>200</code> | Windows 运维接口或本地诊断 |
| 89 | <code>-Milliseconds</code> · <code>200</code> | Windows 运维接口或本地诊断 |
| 91 | <code>'sticker page readiness timeout'</code> | Windows 运维接口或本地诊断 |
| 96 | <code>-ne</code> · <code>0</code> · <code>"database operation failed ($LASTEXITCODE)"</code> | Windows 运维接口或本地诊断 |
| 100 | <code>'previous.json'</code> | Windows 运维接口或本地诊断 |
| 102 | <code>--restore</code> · <code>'database'</code> | Windows 运维接口或本地诊断 |
| 103 | <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 104 | <code>-not</code> · <code>-LiteralPath</code> · <code>-or</code> · <code>-ne</code> | Windows 运维接口或本地诊断 |


### ops/start-bot.ps1

| 行 | 值 | 归属 |
|---:|---|---|
| 9 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> · <code>'runtime.json'</code> | Windows 运维接口或本地诊断 |
| 13 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 21 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 38 | <code>'N'</code> | Windows 运维接口或本地诊断 |
| 51 | <code>-Filter</code> · <code>"Name='aglibot.exe' AND ParentProcessId=$($r.ProcessId)"</code> | Windows 运维接口或本地诊断 |
| 52 | <code>-eq</code> | Windows 运维接口或本地诊断 |


### ops/start-stickers-web.ps1

| 行 | 值 | 归属 |
|---:|---|---|
| 14 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 28 | <code>-Encoding</code> · <code>-Raw</code> · <code>-LiteralPath</code> | Windows 运维接口或本地诊断 |
| 30 | <code>''</code> | Windows 运维接口或本地诊断 |
| 32 | <code>-not</code> · <code>-contains</code> · <code>'stickers_web_exe'</code> | Windows 运维接口或本地诊断 |
| 35 | <code>' stickers-web'</code> | Windows 运维接口或本地诊断 |
| 37 | <code>-not</code> · <code>-or</code> · <code>-LiteralPath</code> · <code>-PathType</code> · <code>'missing sticker executable'</code> | Windows 运维接口或本地诊断 |
| 38 | <code>-Algorithm</code> · <code>-LiteralPath</code> · <code>-ne</code> · <code>'sticker executable hash mismatch'</code> | Windows 运维接口或本地诊断 |
| 53 | <code>"cmd.exe /d /s /c `"set `"AGLI_ROOT=$rt`"&amp;&amp; `"$pageExe`"$pageArgs --port $Port 1&gt;`"$out`" 2&gt;`"$err`"`""</code> | Windows 运维接口或本地诊断 |
| 61 | <code>-Filter</code> · <code>"Name='$pageName' AND ParentProcessId=$($r.ProcessId)"</code> | Windows 运维接口或本地诊断 |
| 62 | <code>-eq</code> | Windows 运维接口或本地诊断 |
| 65 | <code>-Format</code> | Windows 运维接口或本地诊断 |


### src/bot/tests.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 34 | <code>"fresh"</code> | 仅测试 |


### src/main.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 26 | <code>1</code> | 命令、存储协议或本地诊断 |
| 29 | <code>"migrate-bson"</code> | 命令、存储协议或本地诊断 |
| 33 | <code>"stickers-recaption"</code> | 命令、存储协议或本地诊断 |
| 34 | <code>"stickers-web"</code> · <code>"use the standalone stickers-web executable"</code> | 命令、存储协议或本地诊断 |
| 35 | <code>"import-jsonl"</code> · <code>"use the legacy release to import JSONL into an isolated MongoDB, then migrate-bson"</code> | 命令、存储协议或本地诊断 |
| 36 | <code>"rehearse-startup"</code> | 命令、存储协议或本地诊断 |
| 37 | <code>"usage: aglibot [migrate-bson &#124; stickers-recaption &#124; rehearse-startup]; run without arguments to start the bot"</code> | 命令、存储协议或本地诊断 |
| 58 | <code>"invalid rehearsal directory"</code> | 命令、存储协议或本地诊断 |
| 60 | <code>"rehearsal_"</code> | 命令、存储协议或本地诊断 |
| 61 | <code>"AGLI_EXPECT_DATABASE"</code> | 命令、存储协议或本地诊断 |
| 62 | <code>"rehearsal requires a matching rehearsal database"</code> | 命令、存储协议或本地诊断 |
| 63 | <code>"offline rehearsal"</code> | 命令、存储协议或本地诊断 |
| 137 | <code>"AGLI is up"</code> | 命令、存储协议或本地诊断 |


### src/mind/reflect.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 311 | <code>60</code> | 仅测试 |


### src/store/migrate.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 62 | <code>0</code> · <code>3</code> · <code>1</code> | 命令、存储协议或本地诊断 |
| 67 | <code>"--help"</code> | 命令、存储协议或本地诊断 |
| 68 | <code>"{HELP}"</code> | 命令、存储协议或本地诊断 |
| 69 | <code>0</code> | 命令、存储协议或本地诊断 |
| 71 | <code>"--dry-run"</code> | 命令、存储协议或本地诊断 |
| 72 | <code>"--backup"</code> · <code>"--restore"</code> · <code>"--copy-to-empty"</code> | 命令、存储协议或本地诊断 |
| 75 | <code>2</code> | 命令、存储协议或本地诊断 |
| 77 | <code>1</code> | 命令、存储协议或本地诊断 |
| 80 | <code>"--apply"</code> · <code>"--dry-run"</code> · <code>"--preflight"</code> · <code>"--legacy-check"</code> | 命令、存储协议或本地诊断 |
| 83 | <code>"{HELP}"</code> | 命令、存储协议或本地诊断 |
| 89 | <code>"AGLI_EXPECT_DATABASE"</code> | 命令、存储协议或本地诊断 |
| 90 | <code>"database mismatch"</code> | 命令、存储协议或本地诊断 |
| 94 | <code>1</code> | 命令、存储协议或本地诊断 |
| 96 | <code>"--backup"</code> | 命令、存储协议或本地诊断 |
| 97 | <code>"--restore"</code> | 命令、存储协议或本地诊断 |
| 99 | <code>0</code> | 命令、存储协议或本地诊断 |
| 101 | <code>"--legacy-check"</code> | 命令、存储协议或本地诊断 |
| 106 | <code>"record"</code> · <code>"$not"</code> · <code>"$type"</code> · <code>"string"</code> | 命令、存储协议或本地诊断 |
| 109 | <code>"native records require legacy backup restoration"</code> | 命令、存储协议或本地诊断 |
| 118 | <code>"_counters"</code> · <code>"tasks"</code> | 命令、存储协议或本地诊断 |
| 119 | <code>"native schema requires legacy backup restoration"</code> | 命令、存储协议或本地诊断 |
| 121 | <code>0</code> | 命令、存储协议或本地诊断 |
| 127 | <code>"--apply"</code> | 命令、存储协议或本地诊断 |
| 130 | <code>"--preflight"</code> | 命令、存储协议或本地诊断 |
| 131 | <code>3</code> | 命令、存储协议或本地诊断 |
| 133 | <code>0</code> | 命令、存储协议或本地诊断 |
| 138 | <code>"reviews"</code> | 命令、存储协议或本地诊断 |
| 142 | <code>"record"</code> | 命令、存储协议或本地诊断 |
| 148 | <code>2</code> · <code>0</code> · <code>1</code> | 命令、存储协议或本地诊断 |
| 150 | <code>0</code> · <code>1</code> | 命令、存储协议或本地诊断 |
| 151 | <code>"conflicting review IDs"</code> | 命令、存储协议或本地诊断 |
| 160 | <code>"episodes"</code> | 命令、存储协议或本地诊断 |
| 164 | <code>"record"</code> | 命令、存储协议或本地诊断 |
| 177 | <code>"{name} {} {hash:x}"</code> | 命令、存储协议或本地诊断 |
| 188 | <code>"state"</code> · <code>"state.json"</code> | 命令、存储协议或本地诊断 |
| 215 | <code>0</code> | 命令、存储协议或本地诊断 |
| 227 | <code>0</code> | 命令、存储协议或本地诊断 |
| 237 | <code>"episode_graph"</code> | 命令、存储协议或本地诊断 |
| 239 | <code>"active_episode_ids"</code> | 命令、存储协议或本地诊断 |
| 242 | <code>0</code> | 命令、存储协议或本地诊断 |
| 247 | <code>"review_fields"</code> | 命令、存储协议或本地诊断 |
| 254 | <code>"open_widen_ids"</code> | 命令、存储协议或本地诊断 |
| 267 | <code>"imported_followups"</code> | 命令、存储协议或本地诊断 |
| 302 | <code>"episode graph verification failed"</code> | 命令、存储协议或本地诊断 |
| 308 | <code>"missing imported task"</code> | 命令、存储协议或本地诊断 |
| 311 | <code>"task verification failed"</code> | 命令、存储协议或本地诊断 |
| 322 | <code>"review verification failed"</code> | 命令、存储协议或本地诊断 |
| 429 | <code>"id"</code> · <code>"old"</code> · <code>"title"</code> · <code>"fixture"</code> · <code>"kind"</code> · <code>"research"</code> · <code>"status"</code> · <code>"done"</code> | 仅测试 |
| 430 | <code>"requester"</code> · <code>"owner"</code> · <code>"created"</code> · <code>"updated"</code> | 仅测试 |
| 432 | <code>"unattributed\n- 11-01 08:10 补充（qq / chat / 1）：多字节\n"</code> | 仅测试 |
| 433 | <code>1</code> | 仅测试 |
| 435 | <code>"task_id"</code> · <code>"old"</code> · <code>"reviewed_followups_bytes"</code> · <code>2</code> · <code>"work_round"</code> · <code>1</code> | 仅测试 |
| 437 | <code>2</code> | 仅测试 |
| 439 | <code>"changed"</code> | 仅测试 |
| 444 | <code>"requires isolated AGLI_TEST_MONGO_URL"</code> | 仅测试 |
| 449 | <code>"AGLI_TEST_MONGO_URL"</code> | 仅测试 |
| 451 | <code>"mongodb://127.0.0.1:"</code> | 仅测试 |
| 452 | <code>"expected loopback port"</code> | 仅测试 |
| 454 | <code>27017</code> · <code>0</code> · <code>"use isolated mongod"</code> | 仅测试 |
| 457 | <code>"test_{}"</code> | 仅测试 |
| 461 | <code>"target"</code> | 仅测试 |
| 462 | <code>"tasks/old"</code> | 仅测试 |
| 464 | <code>"- 11-01 08:10 补充（qq / chat / 1）：方案 A\n第二行\n"</code> | 仅测试 |
| 465 | <code>"- 11-01 08:11 补充（qq / chat / 无消息编号）：方案 B\n"</code> | 仅测试 |
| 466 | <code>"followups.md"</code> · <code>"{first}{second}"</code> | 仅测试 |
| 468 | <code>"board.yaml"</code> | 仅测试 |
| 469 | <code>"tasks: [{id: old, title: t, kind: research, status: active, requester: owner, created: '2026-11-01T00:00:00Z', updated: '2026-11-02T00:00:00Z'}]"</code> | 仅测试 |
| 473 | <code>"archive"</code> | 仅测试 |
| 483 | <code>"_order"</code> · <code>1</code> | 仅测试 |
| 484 | <code>"ns"</code> | 仅测试 |
| 485 | <code>"episodes"</code> | 仅测试 |
| 498 | <code>1</code> | 仅测试 |
| 502 | <code>"task_id"</code> · <code>"old"</code> · <code>"reviewed_followups_bytes"</code> · <code>"work_round"</code> · <code>2</code> | 仅测试 |
| 505 | <code>"_order"</code> · <code>3</code> | 仅测试 |
| 506 | <code>"reviews"</code> | 仅测试 |
| 509 | <code>"messages"</code> · <code>"episodes"</code> · <code>"reviews"</code> | 仅测试 |
| 514 | <code>"_order"</code> · <code>1</code> | 仅测试 |
| 524 | <code>"backup"</code> | 仅测试 |
| 528 | <code>0</code> · <code>2</code> | 仅测试 |
| 541 | <code>2</code> | 仅测试 |
| 542 | <code>"old"</code> | 仅测试 |
| 543 | <code>2</code> | 仅测试 |
| 544 | <code>0</code> · <code>2</code> | 仅测试 |
| 545 | <code>0</code> · <code>"方案 A\n第二行"</code> | 仅测试 |
| 546 | <code>0</code> · <code>"方案 B"</code> | 仅测试 |
| 572 | <code>"sources"</code> · <code>"old"</code> | 仅测试 |


### src/store/migrate/followups.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 9 | <code>"- "</code> | 命令、存储协议或本地诊断 |
| 10 | <code>" 补充（"</code> | 命令、存储协议或本地诊断 |
| 11 | <code>"2000-{date}"</code> · <code>"%Y-%m-%d %H:%M"</code> | 命令、存储协议或本地诊断 |
| 12 | <code>"）："</code> | 命令、存储协议或本地诊断 |
| 13 | <code>" / "</code> | 命令、存储协议或本地诊断 |
| 24 | <code>"无消息编号"</code> | 命令、存储协议或本地诊断 |
| 35 | <code>"{:x}"</code> | 命令、存储协议或本地诊断 |
| 37 | <code>"legacy followups changed after import"</code> | 命令、存储协议或本地诊断 |
| 41 | <code>0</code> | 命令、存储协议或本地诊断 |
| 42 | <code>'\n'</code> | 命令、存储协议或本地诊断 |
| 43 | <code>0</code> | 命令、存储协议或本地诊断 |
| 56 | <code>"task_id"</code> | 命令、存储协议或本地诊断 |
| 59 | <code>"reviewed_followups_bytes"</code> | 命令、存储协议或本地诊断 |
| 60 | <code>"work_round"</code> | 命令、存储协议或本地诊断 |
| 61 | <code>0</code> | 命令、存储协议或本地诊断 |
| 65 | <code>2</code> | 命令、存储协议或本地诊断 |
| 66 | <code>0</code> · <code>1</code> | 命令、存储协议或本地诊断 |
| 70 | <code>'\r'</code> · <code>'\n'</code> | 命令、存储协议或本地诊断 |
| 73 | <code>1</code> | 命令、存储协议或本地诊断 |
| 74 | <code>2</code> | 命令、存储协议或本地诊断 |
| 88 | <code>1</code> | 命令、存储协议或本地诊断 |
| 89 | <code>"followup sequence exhausted"</code> | 命令、存储协议或本地诊断 |
| 113 | <code>"board.yaml"</code> | 命令、存储协议或本地诊断 |
| 121 | <code>"duplicate legacy task ID"</code> | 命令、存储协议或本地诊断 |
| 125 | <code>"tasks"</code> | 命令、存储协议或本地诊断 |
| 133 | <code>"followups.md"</code> | 命令、存储协议或本地诊断 |
| 140 | <code>"invalid task directory"</code> | 命令、存储协议或本地诊断 |
| 149 | <code>"followups without task metadata"</code> | 命令、存储协议或本地诊断 |


### src/store/mod.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 60 | <code>"Vec::is_empty"</code> | 命令、存储协议或本地诊断 |
| 355 | <code>"Option::is_none"</code> | 命令、存储协议或本地诊断 |


### src/store/snapshot.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 35 | <code>"{n}.bson"</code> | 命令、存储协议或本地诊断 |
| 43 | <code>"_id"</code> · <code>1</code> | 命令、存储协议或本地诊断 |
| 45 | <code>0</code> | 命令、存储协议或本地诊断 |
| 52 | <code>1</code> | 命令、存储协议或本地诊断 |
| 54 | <code>"{:x}"</code> | 命令、存储协议或本地诊断 |
| 65 | <code>"snapshot requires ordinary collections with default options"</code> | 命令、存储协议或本地诊断 |
| 89 | <code>"manifest.bson"</code> | 命令、存储协议或本地诊断 |
| 91 | <code>"manifest.sha256"</code> | 命令、存储协议或本地诊断 |
| 92 | <code>"{:x}"</code> | 命令、存储协议或本地诊断 |
| 102 | <code>0</code> · <code>4</code> | 命令、存储协议或本地诊断 |
| 105 | <code>5</code> · <code>16</code> · <code>1024</code> · <code>"invalid BSON size"</code> | 命令、存储协议或本地诊断 |
| 106 | <code>0</code> | 命令、存储协议或本地诊断 |
| 107 | <code>4</code> | 命令、存储协议或本地诊断 |
| 108 | <code>4</code> | 命令、存储协议或本地诊断 |
| 113 | <code>"manifest.bson"</code> | 命令、存储协议或本地诊断 |
| 115 | <code>"{:x}"</code> · <code>"manifest.sha256"</code> | 命令、存储协议或本地诊断 |
| 116 | <code>"manifest checksum mismatch"</code> | 命令、存储协议或本地诊断 |
| 122 | <code>0</code> | 命令、存储协议或本地诊断 |
| 125 | <code>1</code> | 命令、存储协议或本地诊断 |
| 128 | <code>"{:x}"</code> | 命令、存储协议或本地诊断 |
| 129 | <code>"snapshot checksum mismatch"</code> | 命令、存储协议或本地诊断 |
| 139 | <code>"collection count mismatch"</code> | 命令、存储协议或本地诊断 |
| 142 | <code>"missing collection"</code> | 命令、存储协议或本地诊断 |
| 146 | <code>"database checksum mismatch"</code> | 命令、存储协议或本地诊断 |
| 156 | <code>"index mismatch"</code> | 命令、存储协议或本地诊断 |
| 158 | <code>"{} {count} {digest}"</code> | 命令、存储协议或本地诊断 |
| 167 | <code>"admin"</code> · <code>"local"</code> · <code>"config"</code> | 命令、存储协议或本地诊断 |
| 168 | <code>"reserved database"</code> | 命令、存储协议或本地诊断 |
| 173 | <code>"backup server or database mismatch"</code> | 命令、存储协议或本地诊断 |
| 179 | <code>"copy requires empty destination"</code> | 命令、存储协议或本地诊断 |
| 186 | <code>"restoring BSON"</code> | 命令、存储协议或本地诊断 |
| 189 | <code>"_id"</code> · <code>1</code> | 命令、存储协议或本地诊断 |


### src/store/tests.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 44 | <code>"e1"</code> | 仅测试 |


### src/work/board.rs

| 行 | 值 | 归属 |
|---:|---|---|
| 64 | <code>"tasks"</code> · <code>"followups.md"</code> | 命令、存储协议或本地诊断 |
