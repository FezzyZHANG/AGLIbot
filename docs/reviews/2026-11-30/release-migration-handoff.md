# #104 发布迁移交回报告

`fix/release-migrate` 基于 `c4c4c9d`。实现和合成验收覆盖 #105、#106、#107、R08 的子命令部分及 R24。#104 的线上库副本验收由 Opus 执行。[彩排步骤及恢复命令](../../DEPLOY.md)

本报告记录首轮交付。独立评审后的变化及回归探针见[复审交回报告](release-review-followup.md)。

## 1. 文件改动

| 文件 | 项目 | 改动 |
|---|---|---|
| `ops/deploy.ps1` | R07、R24 | 按目标 Cargo bin 构建，在切换前预检、停写、备份、迁移和复检，保存旧指针及独立恢复工具。 |
| `ops/release-transaction.ps1` | R07、R24 | 停止本运行时的启动器与写入进程，原子换指针，以启动器、映像、日志和 HTTP 核对就绪，并实现检查点回滚。 |
| `ops/start-bot.ps1` | R07 | 每次生成独立日志，登记正确映像的服务 PID 和启动器 PID。 |
| `ops/start-stickers-web.ps1` | R24 | 按指针字段选择独立 exe 或旧子命令，校验相应哈希并登记进程身份。 |
| `ops/rehearse-migration.ps1` | R07 | 从源库备份恢复到随机空库，准备独立根、隔离渠道、执行校验和启动彩排，筛选输出。 |
| `src/main.rs` | R07、R08 | 显式分派命令，拒绝未知及退役入口，并支持副本的无渠道初始化。 |
| `src/store/migrate.rs` | R01、R02、R07、审查项 | 实现预检协议、迁移计划和回读验证，比较归档图及每条审查的五个指定字段。 |
| `src/store/migrate/followups.rs` | R02 | 解析旧格式的多行补充，匹配任务及审查类别、字节边界和轮次，保留无法确认的补充。 |
| `src/store/snapshot.rs` | R07 | 读写原始 BSON 备份、集合和索引清单，按计数与 SHA-256 校验源库、文件及恢复结果。 |
| `src/store/mod.rs` | R01、R02 | 保存来源和旧文件导入收据，在统一的召回接口中过滤归档原文。 |
| `src/store/mongo.rs` | R01、R07、审查项 | 提供全量 episode 读取、复用原生审查解码并记录连接主机以约束覆盖恢复。 |
| `src/store/mem.rs` | R01 | 内存实现通过同一召回过滤入口返回活动 episode。 |
| `src/work/board.rs` | R02 | 复用看板元数据、ID 校验和补充导入逻辑，覆盖直接打开旧看板的路径。 |
| `src/mind/reflect.rs` | R01 | 新提取的原始 episode 和反思夹具初始化为空来源。 |
| `src/social/privacy.rs` | R01 | 更新召回测试的 episode 构造。 |
| `src/bot/tests.rs` | R01 | 更新 bot 上下文测试的 episode 构造。 |
| `src/store/tests.rs` | R01 | 更新存储公共夹具。 |
| `docs/DEPLOY.md` | R07、R24 | 更新部署、回退、单独数据库恢复和副本彩排手册。 |
| `docs/reviews/2026-11-30/release-migration-literals.md` | 全组 | 列出新增协议值、运维常量、夹具和代码位置。 |
| `docs/reviews/2026-11-30/release-migration-handoff.md` | 全组 | 记录实现范围、验收证据和恢复边界。 |

## 2. 测试

- `cargo build --locked`、`cargo clippy --locked --all-targets -- -D warnings` 通过。
- `cargo test --locked` 在 `RUST_TEST_THREADS=1` 下通过，库测试 305 项、贴纸程序 5 项，11 项 opt-in 测试按默认设置跳过。此前并行运行时，既有的 `timeout_kills_child_and_grandchild` 和 `cancel_token_kills_child_and_grandchild_promptly` 超时。测试代码及原超时保持仓库原值。
- 新增 `ambiguous_followup_receipts_stay_pending` 与 `legacy_release_roundtrip`。前者检查错误 UTF-8 字节位置、无来源正文及重复导入；后者使用独立 MongoDB、旧包装记录、唯一顺序索引、摘要及原文、多行补充、四类审查和四种状态，测试重复迁移及备份恢复。
- `cargo test --locked --lib store:: -- --ignored --test-threads=1` 在独立的 127.0.0.1:56027 完成两个存储集成测试，另一项为既有的 `live_mongo_contract`。端口由操作系统分配。
- Windows PowerShell 5.1 正常入口完成 `590a346 → f208181 → -Rollback → 590a346`。两个布局均实际构建并启动 bot 与贴纸页，校验本次 bot 日志标记、监听 PID 及 HTTP 200。回滚后旧指针文件的 SHA-256 与切换前一致，库通过旧格式检查。就绪失败的测试中也执行过自动数据库恢复及旧服务重启。
- 独立彩排脚本在本机生成的夹具上完成备份、空库恢复、预检、应用、复检及无渠道启动。未知命令、`import-jsonl` 和旧主程序 `stickers-web` 均退出 1。

## 3. 硬编码清单

按用途、文件、行号和仅测试值整理。[完整清单](release-migration-literals.md)

## 4. 主人配置

生产 `config/` 无需修改。部署使用运行时既有 Mongo 连接和数据库名。备份路径需要足够磁盘空间，运行账户需要读取、创建和恢复集合与索引的权限。彩排所需的库名、目录及渠道禁用配置均只作用于副本。

## 5. Brief 差异

每次切换都做数据库检查点。即使预检显示无需迁移，新进程仍可能在就绪失败前更新存储。旧程序没有安全的预检入口，旧目标由运行脚本的修复版 checkout 构建维护工具。日常启动要求至少一个聊天渠道，因此无渠道彩排使用 `rehearse-startup`，运行真实的存储、模型路由、控制面与 bot 初始化后退出。线上初始计数以 Opus 实际复制时的回执为准。

## 6. 剩余验收与风险

- 尚待 Opus 用线上库副本复核有效召回、两份历史补充及 Open Widen 审查。合成测试验证了保留规则。此分支没有访问线上数据库及在线运行时的私有资料。
- 快照要求停写。其他程序仍写入同一数据库时，跨集合的一致时点无法保证。覆盖恢复会丢弃备份之后的写入。
- Mongo 备份覆盖普通默认集合及索引。文件系统中的媒体原件、工作产物、配置和密钥，以及已经发出的外部消息，需要单独考虑。已经被其他迁移擦掉的来源、损坏或遗失的唯一备份，需要更早的独立备份。
- 恢复中磁盘、权限或连接出错可能留下部分恢复的库。保持停写，纠正故障后从完整检查点重试。旧二进制的可运行性与数据库格式需分别验收。
- 旧补充只写了月日时分。首轮实现以任务更新时间填充新记录的完整时间戳，复审后已按本地时区和任务创建年份恢复旧文件记录的时分，消费位置仅取可验证的字节边界。
