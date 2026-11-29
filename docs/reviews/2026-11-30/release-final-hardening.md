# 发布阻断单最后一轮加固

本轮以 `9edac8d` 为基线，仅在 `fix/release-migrate` 完成。自动恢复的截止点是启动第一个新服务之前持久化的 `launching`。从这一步开始，是否牺牲检查点之后的写入由操作员决定。

## 1. 改动

| 文件 | 对应项 | 改动 |
|---|---|---|
| `ops/deploy.ps1` | R07，F01/F02/F03/F06/A04 | 预检至换指针的错误进入自动恢复；新进程启动及后续错误保留现场。维护命令使用脚本 checkout 构建的工具。 |
| `ops/release-transaction.ps1` | R07/R24，F06/F07 | 首次创建标记时实际验证同目录替换；如监听者 PID 更换，在 HTTP 和回执写入后核对两个进程及端口。人工覆盖数据库之前提示写入损失。 |
| `ops/rehearse-migration.ps1` | R07，A01/A07 | 创建探测根或目标目录前拒绝 Mongo 环境覆盖，对空根能力探测设置超时并终止超时进程。 |
| `src/store/migrate.rs` | R07，审查 A09 | 按逻辑 ID 排序，对完整审查记录只归一时间戳；预检拒绝重复 ID，应用后复核审查的实际文档条数及每条记录。 |
| `src/store/mod.rs` | 审查 A09 | 为 ReviewItem 派生整条记录的相等比较，新增字段也将参与比较。 |
| `ops/tests/release-review.ps1` | R07/R24 | 新增六组以 9edac8d 为对照的故障探针，更新旧探针对人工回滚边界的断言。 |
| `docs/DEPLOY.md` | R07/R24，F04 | 记录服务启动边界、贴纸文件风险、维护工具来源、单独还原库名断言及迁移中断的诊断与回滚步骤。 |
| `docs/reviews/2026-11-30/release-migration-literals.md` | 全组 | 补录阶段、超时、诊断、临时目录位置、编码和合成集合与字段。 |
| 本报告 | 全组 | 记录复现方式、前后差异和验收范围。 |

## 2. 验收

- `cargo build --locked`、`cargo test --locked` 和 `cargo clippy --locked --all-targets -- -D warnings` 通过。默认测试串行运行，通过 317 项（库 309、贴纸 5、CLI 3），默认跳过 11 项。
- 新增 `review_receipt_includes_every_serialized_field`。强化 `review_receipts_compare_timestamps_at_millisecond_precision`，覆盖同一毫秒内 1 纳秒及跨毫秒的差异。`legacy_release_roundtrip` 分别验证同内容的旧包装、原生记录发生逻辑 ID 冲突时的行为，并断言伤及条数的迁移无法开始。
- 真实独立 MongoDB 9.0 上，`legacy_release_roundtrip` 和 `live_mongo_contract` 均通过。复跑时设置 `AGLI_TEST_MONGO_URL` 为自己启动的非默认回环端口，运行 `cargo test --locked --lib store:: -- --ignored --test-threads=1`。
- 以两个真实版本的 CLI 分别处理相同合成数据。逐字段改变 subject、detail、notified、urgent、pushed，基线回执在五次变动中均未变化，修订版五次都改变。基线将两份相同的旧包装合为一份，修订版拒绝应用并保留两份。两份内容相同、逻辑 ID 相同、物理键不同的原生记录，预检退出码从 0 变为 1。
- 用 Windows PowerShell 5.1 在仓库根目录运行 `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\ops\tests\release-review.ps1`。21 组历史场景比较 26acd5a，以下六组比较 9edac8d。两边分别启动独立进程，共 54 次。

| 新探针 | 9edac8d | 修订版 |
|---|---|---|
| receipt-write | 新贴纸进程启动后写回执失败，恢复数据库并拉起旧服务 | 保留候选指针和 launching 标记；错误含人工恢复命令及写入损失 |
| exit-during-http | 替换 PID 的 HTTP 请求期间 bot 退出，部署仍成功 | 末次进程复核失败，保留现场 |
| replace-denied | 首次实际 File.Replace 失败前已经进入停写 | 旧服务仍运行，旧指针原样保留 |
| rehearsal-env | 带 MONGO_URL 的彩排创建目标目录并调用维护程序 | 在探测和创建目标目录前失败 |
| slow-help | 等待合成程序睡眠结束后继续访问源根 | 10 秒超时终止探测进程，源根未用于维护调用 |
| checkout-tool | 原生目标自己的 exe 成为检查点中的维护工具 | 检查点保存与目标映像可区分的脚本 checkout 构建产物 |

真实部署往返通过 `deploy.ps1` 的正常入口执行。先部署 590a346，再部署最终提交，随后使用第二个检查点 `-Rollback`。三个阶段都要通过 bot 日志、贴纸 HTTP 200、PID 映像及监听归属检查。验收末尾核对原指针文件的 SHA-256 和 `--legacy-check`。最终 SHA、实际指针摘要和清理结果随交回消息提供。

## 3. 硬编码清单

[最终加固及历史清单](release-migration-literals.md)列出代码位置、固定原因及仅测试值。在线计数、测试端口和合成库名均不参与业务决策。

## 4. 配置

无需修改 `config/`。部署和副本彩排从没有 `MONGO_*` 的进程执行。单独恢复前，在修复版仓库根目录指定已核实的 `AGLI_ROOT` 和 `AGLI_EXPECT_DATABASE`。[操作手册](../../DEPLOY.md)

## 5. 与 brief 的差异

- 为满足审查物理数守恒，对相同内容的旧包装重复 ID 也在预检拒绝。它们在目标 schema 共用主键，接受迁移会少一份物理文档。源数据保留，操作员可独立诊断冲突。
- 自动恢复沿用本次事务固定并校验过的维护副本。人工 `-Rollback` 从执行脚本的 checkout 重新构建维护工具，兼容检查点内维护 exe 原本可能来自目标提交的情况；原检查点工具的哈希仍会校验。
- 四个指定故障之外，对帮助进程超时和维护工具来源各增加一组比较。真实库副本和线上服务按分工由 Opus 验收。

## 6. 风险与 #111 边界

进入 launching 就可能已有写入。人工回滚会覆盖检查点之后的数据库写入；检查点恢复不了被删的贴纸原件或已发送的消息。备份损坏、磁盘写满或恢复中断时需保持停写，修复故障后用完整检查点重试。

按裁决留给 #111 的事项包括单独启动入口与事务标记的并发竞态、复制 exe 后的落盘保证、迁移中断的中间态和旧补充年份推断。本轮只为中间态补充诊断与恢复步骤。
