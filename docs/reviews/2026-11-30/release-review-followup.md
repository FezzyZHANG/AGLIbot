# 发布迁移复审交回报告

## 1. 改动

基线为 `26acd5a`，分支为 `fix/release-migrate`。首轮 #105–107 的改动见[首轮交回报告](release-migration-handoff.md)。

| 文件 | 对应项 | 本轮改动 |
|---|---|---|
| `ops/deploy.ps1` | R07、R24 | 在停写前检查恢复材料并写入事务标记，拒绝无预检的原生目标，按 bot 就绪时点决定是否自动恢复，恢复失败时同时报告两个错误。 |
| `ops/release-transaction.ps1` | R07、R24 | 写透事务文件，校验文件哈希，固定维护命令的目标库和私有日志，先验收贴纸页，再验收 bot，最后复核进程映像和端口。 |
| `ops/start-bot.ps1` | R07 | 对事务标记和指针摘要做检查，只将本运行时下的 bot 映像计为重复启动。 |
| `ops/start-stickers-web.ps1` | R07、R24 | 两种发布布局都检查启动许可和非空摘要，已解析路径按字面值读取。 |
| `ops/rehearse-migration.ps1` | R07、R08 | 先在空根探测 exe 的帮助协议，再检查实际配置目录，通过后才使用源库做备份。 |
| `src/store/migrate.rs` | R07、R08、审查 | 数据库操作前拒绝保留库，增加离线目录检查、物理计数校验、审查记录重复检查及毫秒级时间回执。 |
| `src/store/migrate/followups.rs` | R02 | 根据旧补充头的月日时分和任务创建时间推断最近的本地年份，无法确定时沿用任务更新时间。 |
| `src/store/snapshot.rs` | R07 | 对比原始索引记录与驱动模型的往返结果，无法完整表示时中止备份，清单及其摘要同步到盘。 |
| `tests/migration_cli.rs` | R07、R08 | 通过真正的 CLI 测试空根能力、保留库及非默认目录。 |
| `ops/tests/release-review.ps1` | R07、R24 | 在合成运行时分别运行基线与当前脚本，注入 21 组故障或边界条件并断言结果。 |
| `docs/DEPLOY.md` | R07、R24 | 更新中断恢复、验收顺序、回滚影响、备份限制和副本彩排步骤。 |
| `docs/reviews/2026-11-30/release-migration-handoff.md` | 全组 | 从首轮报告链接到本轮验收，标明补充时间的首轮行为。 |
| `docs/reviews/2026-11-30/release-migration-literals.md` | 全组 | 增补事务协议、诊断、测试数据和完整 HELP。 |
| 本报告 | 全组 | 记录复现步骤、验收边界及故障的预期结果。 |

## 2. 测试

`cargo build --locked`、`cargo test --locked`、`cargo clippy --locked --all-targets -- -D warnings` 均通过。本轮修改的 Rust 文件通过 rustfmt 检查。额外执行的全仓格式检查报告既有文件格式差异，包含 src/bin/stickers_web.rs。测试进程使用 `RUST_TEST_THREADS=1`。默认套件通过 316 项（库 308、贴纸程序 5、CLI 3），另有 11 项 opt-in。独立 MongoDB 9.0 在非默认回环端口 54502 执行以下命令，`legacy_release_roundtrip` 和 `live_mongo_contract` 均通过。复跑时将端口换成本次临时实例实际监听的端口。

```powershell
$env:AGLI_TEST_MONGO_URL = 'mongodb://127.0.0.1:54502'
cargo test --locked --lib store:: -- --ignored --test-threads=1
```

| 新增或扩展测试 | 检查点 |
|---|---|
| `empty_root_identifies_all_rehearsal_capabilities` | 空根 help 成功且包含三个必需标记。另用真正的 590a346 exe 与不存在的源路径验证脚本先报不支持的 exe。 |
| `maintenance_rejects_reserved_databases_before_connecting` | 所有维护模式对三个系统库均返回保留库错误，即使连接 URI 无效。 |
| `rehearsal_layout_checks_each_resolved_directory` | 用实际配置解析分别改变三个目录；默认布局可以离线通过，每个偏离值都被拒绝。 |
| `unknown_index_fields_are_rejected` | 可表示的索引通过，带未知字段的索引失败。 |
| `review_receipts_compare_timestamps_at_millisecond_precision` | 同一毫秒内的差异视为相等，跨一毫秒必须被发现。 |
| `followup_clock_uses_nearest_local_year_across_new_year` | 一月和十二月两个方向的跨年记录均恢复到旧文件的本地时分。 |
| `legacy_release_roundtrip` | 扩展真实 Mongo 夹具。逻辑 ID 相同但源 JSON 字节不同的审查被拒绝，相同内容可合并。另验证物理记录覆盖能被计数校验发现，以及服务器真实返回的 prepareUnique 会阻止备份。原有 R01 召回、R02 消费位置、审查字段及幂等断言继续运行。 |

Windows PowerShell 5.1 在仓库根目录运行以下命令。21 组全部通过，共 42 次进程级对照。探针读取 `26acd5a` 的五个原脚本作为对照，每个场景各运行两个独立进程。临时输入和日志位于被忽略的 `target/rr-*`，WMI、构建和数据库维护使用合成替身。

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ops\tests\release-review.ps1
```

| 探针场景 | 基线表现及修复后的断言 |
|---|---|
| marker、start-bot、start-page | 基线在有活动标记时继续部署或进入启动器；修复后从三个入口均能拦截。 |
| success、page-fails | 基线先起 bot，贴纸失败时新 bot 已启动；修复后贴纸先验收，失败时仅重启旧服务。成功结束删除标记。 |
| final-fails、final-port、final-image | 基线返回成功；模拟末次复核时进程消失、监听者不符、映像不符，修复后保留事务现场并提示人工回滚。 |
| final-replaced | 贴纸页初次就绪后，原 PID 消失，同一启动器下的正确映像接管端口。基线留下旧 PID；修复后重新校验监听归属和 HTTP 200，再记录实际提供服务的 PID。 |
| interrupted-backup、previous-lost、old-hash | 基线无法从未改库的备份阶段恢复、可能误删指针或继续启动；修复后可从前述阶段重启，丢失必需材料及旧映像摘要错误都会被拦住。 |
| ambient、pin、bare-native | 基线接受环境覆盖、维护进程缺少库名断言、旧原生目标能继续部署；修复后分别拒绝、设置预期库及阻断构建。 |
| wrong-exe、custom-layout | 基线将源运行时交给不支持彩排的程序或继续使用固定目录；修复后能力探测只接触空根，目录不符在备份前退出。 |
| other-bot、brackets | 修复后其他运行时的 bot 不影响本次启动，包含方括号的路径可部署。 |
| stderr、double-failure | 基线控制台泄露夹具错误或仅显示恢复错误；修复后维护 stderr 仅出现在检查点日志，双重失败同时报告两阶段退出码。 |

真实双服务验收使用独立 590a346 源仓库、合成运行时及独立 mongod。依次执行 `deploy.ps1 -Runtime $rt -Commit 590a346 -Force`、`deploy.ps1 -Runtime $rt -Commit $sha -Force`、`deploy.ps1 -Runtime $rt -Rollback $checkpoint`。每次核对 bot 就绪日志和贴纸 HTTP 200、映像及监听者，回退后核对原指针文件 SHA-256，执行维护工具的 `--legacy-check`。最终提交号及实际往返回执随交回消息提供。

## 3. 行为性字面量

文件名、环境变量、阶段、字段名、错误文案、完整 HELP、测试专用值和固定原因见[字面量清单](release-migration-literals.md)。探针场景名见上表，探针的固定命令输出、ID、哈希输入和故障均为仅测试数据。

## 4. 配置

主人无需修改 `config/`。部署从运行时 `.env` 读取唯一的 `MONGO_DATABASE`，入口 shell 应当没有已设置的 `MONGO_*`。副本彩排需要默认的 data、work、mind 目录和一个新的私有目标目录。

## 5. 与 brief 的差异

按裁决保留 A13 的完整目标键预检、A16 的已有看板补录及恢复性能问题供独立处理。A07 只校验配置库名和已有备份的地址，A11 只改时间推断，A15 只重定向维护子进程的输出。帮助命令须在空根运行，可在读取库名之前退出。修订范围内没有发现需要另行调整的验收条件。

## 6. 风险

- bot 就绪后可能已经接收新消息。此后最终核验失败会保留现场；人工覆盖恢复会丢弃检查点之后的数据库写入。外部消息和文件系统上的副作用无法通过数据库备份撤销。
- 回滚需要完整检查点、维护工具及先前指针引用的映像。介质损坏、磁盘写满、权限变化或其他写入者继续运行会影响恢复。恢复中的错误可能留下部分恢复的库；应保持停写并从完整检查点重试。
- 旧格式检查点未写入 had_previous，须按生成它的脚本版本及手册处理。同主机地址上的 Mongo 实例被替换无法靠当前地址与库名检测。
- Mongo BSON 日期保留毫秒。原始索引中含驱动无法往返的字段或集合含非默认选项时，备份会中止。临时合成库的验收不代表任何特定线上计数；线上数据与运行时由 Opus 负责。
