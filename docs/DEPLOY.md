# 部署

在线的 bot 不从开发 checkout 运行。这里说明两个目录分别管什么，以及“当前跑的是哪个版本”记在哪里。

脚本使用 Windows PowerShell 5.1，发布目录固定为运行时根下的 `data`。正式发布前先在库副本完成下文的彩排。

## 两个目录

| 目录 | 作用 | 例子 |
|---|---|---|
| 源码仓库（`AGLI_SOURCE`） | git、Moldloft、开发；`ops/deploy.ps1` 从这里构建发布 | `C:\dev\AGLIbot` |
| 运行时根（`AGLI_ROOT`） | 在线 bot 的 `config/`、`mind/`、`data/`、`work/`、`.env` | `C:\dev\AGLIbot-runtime\<名字>` |

运行时根里有两个本机文件，都不进版本库：

- `runtime.json`：`{source}`，供脚本使用。
- `.env`：从源码仓库的 `.env` 复制而来，`MONGO_DATABASE` 指向这个运行时自己的库。bot 先读 `AGLI_ROOT/.env`，再读工作目录下的 `.env`；先读到的值优先。

没有设置 `AGLI_SOURCE` 时，源码仓库就等于 `AGLI_ROOT`，也就是旧的单目录用法，测试和本地开发不受影响。

## release 指针

`<运行时根>/data/release.json` 是“应该运行哪个版本”的唯一记录：

```json
{ "commit": "…", "exe": "…\\aglibot.exe", "exe_sha256": "…", "origin": "manual | evolution:<id>", "at": "…" }
```

### 发布与恢复

1. 在使用运行时账户的干净 PowerShell 中运行 `ops/deploy.ps1 -Runtime $rt -Commit $sha`。确认运行时 `.env` 的 Mongo 地址和唯一的 `MONGO_DATABASE` 定义。部署和回滚都会拒绝带有任意 `MONGO_*` 环境变量的调用进程，并将读出的库名作为 `AGLI_EXPECT_DATABASE` 传给每次维护调用。停止手工任务、其他实例及访问同一库的外部写入者。脚本负责这个运行时中的 bot 与贴纸页。
2. 脚本锁定本运行时，在独立的临时 Git worktree 中离线构建目标提交的 Cargo 二进制，并保留旧映像。运行时配置差异只供核对。默认拒绝部署不包含当前提交的目标，指定 `-Force` 可选择其他提交。
3. 部署脚本从自身所在 checkout 的 Cargo.toml 离线构建维护工具，保存到检查点并校验 SHA-256。预检、备份、迁移和自动恢复均使用这份工具。显式执行 `-Rollback` 时从运行该脚本的 checkout 重新构建维护工具，仍校验原检查点材料。目标源码决定预检模式。原生 schema 目标必须具备 `--preflight` 协议（裸 463363c 会被拒绝）；预检退出 0 表示就绪，3 表示待迁移，1 表示出错。对旧 schema 目标 590a346，`--legacy-check` 只接受旧格式或空库。无参数或 `--dry-run` 也只读，成功返回 0。
4. 停写前，检查旧指针对应的 bot 和贴纸 exe 及其 SHA-256，校验后保存维护工具，持久化事务标记 `data/deploy-transaction.json`。在指针所在目录实际执行一次 File.Replace，成功后才停止两个写入进程，在 `data/deploy-backups/<GUID>/` 保存旧指针、维护工具和数据库检查点。备份包括空集合、索引及所有普通集合的 BSON，逐集合按 `_id` 排序计算计数和 SHA-256，再对磁盘文件和源库重算核对。遇到非默认集合选项、视图或不能由驱动索引模型往返保留的索引字段时中止。检查点的 `checkpoint.json` 显式记录部署前是否已有发布、前后指针摘要和维护工具摘要。完整备份通过校验后才写入 `complete`。集合清单、事务标记及完成标记均写透到磁盘。数据库账号需要列举、查询、建删集合和索引的权限。备份含私密原文，请保存在仅运行时账户和主人可读、空间充足的目录。
5. 停写后再预检，需要时执行 `migrate-bson --apply`。核对 episode 来源、任务补充及完整审查记录，并再次要求预检退出 0。审查的逻辑 ID 必须唯一，迁移前后物理条数必须相同。BSON 日期只保留毫秒，审查时间戳以这一精度比对。新导入的旧心智状态计入 kv 集合的预期新增条数。
6. 切换指针后，在请求启动贴纸页之前，将 `launching` 写入事务标记。此前停写流程出错时，脚本用已完成的检查点恢复数据库和旧指针，重启旧服务；尚未完成备份时按原库重启。恢复也失败时两个错误会一并报告。进入 `launching` 后，启动、回执、就绪或末次复核出错均保留当前指针、进程和标记，提示人工回滚及其写入损失。先验收贴纸页的监听者及 HTTP 200，再启动 bot 并等本次日志出现 `AGLI is up`。默认就绪超时为 90 秒。若监听者 PID 更换，须核验同一启动器下的新映像、监听端口和 HTTP 200，更新回执后再核对 bot、贴纸页 PID、映像和端口。维护命令的输出在检查点的 `maintenance.log`，控制台显示阶段名和退出码。
7. 活动标记会阻止新部署和单独启动。中断后使用该标记记录的检查点执行下面的命令。部署或回滚成功才移除标记。首次部署的检查点显式记录无旧指针，回滚会恢复到无发布状态。首轮旧检查点缺少 checkpoint.json，需核实旧发布材料后按原版手册恢复。

**部署期间不要使用贴纸页。** 新贴纸页先于 bot 开放。此时若删除素材或修改贴纸，数据库回滚会还原旧记录，文件系统上的删除仍然生效，可能留下有记录、没有原文件的贴纸。

```powershell
.\ops\deploy.ps1 -Runtime $rt -Rollback $checkpoint
```

**迁移中断的诊断。** 读取活动标记的 phase、checkpoint 和 release.json 摘要，核对检查点中的 complete、previous_sha256 与 candidate_sha256，并在私有环境内查看 maintenance.log 的最后维护阶段。migrating 阶段可能同时存在旧包装和原生文档，切换阶段的指针也可能已更新。保持停写，核实完整检查点后执行上面的 -Rollback 命令；成功后核对旧指针摘要、双服务及相应格式的只读预检。缺少 complete 且迁移可能已开始时，保留现场并使用更早的完整备份，不要重启写入或直接重跑 --apply。

单独恢复数据库时，先停止所有写入，核对 `AGLI_ROOT`、Mongo 地址和库名，再运行以下命令。替换模式在删除现有集合前校验完整备份、连接主机列表和库名。恢复中断后保持停写，修复磁盘、权限或连接问题后重新执行。

```powershell
# 在修复版仓库根目录运行，$expectedDb 为已核实的运行时库名。
if ([string]::IsNullOrWhiteSpace($expectedDb)) { throw 'expected database is required' }
$env:AGLI_ROOT = $rt
$env:AGLI_EXPECT_DATABASE = $expectedDb
cargo build --locked --offline --bin aglibot --target-dir target
if ($LASTEXITCODE -ne 0) { throw 'maintenance build failed' }
& .\target\debug\aglibot.exe migrate-bson --restore "$checkpoint\database"
if ($LASTEXITCODE -ne 0) { throw 'restore failed' }
```

**回退到 590a346。** 已经升级的库先用迁移前的检查点回退；库仍为旧格式时可直接运行 `ops/deploy.ps1 -Runtime $rt -Commit 590a346 -Force`。目标只有 `aglibot.exe` 时，贴纸入口是 `aglibot.exe stickers-web`，旧指针也按此处理。双二进制发布另记 `stickers_web_exe` 和 `stickers_web_sha256`。只换可执行文件无法逆转 BSON、审查键和任务记录的变更。

**恢复边界。** 回退将丢弃检查点之后的 Mongo 写入。备份涵盖该数据库的集合与索引；媒体原件、任务产物、配置、密钥、日志和外部已发送消息各有独立的生命周期。有外部写入者时跨集合扫描无法提供时间点快照。媒体和任务文件若会被修改，应在停写窗口另存文件系统备份。磁盘或整机损坏需要另一份独立保存的备份。旧迁移已经擦除的 `sources` 只能从更早的备份找回。

### 给 Opus 的副本彩排

1. 构建当前修复版 `cargo build --locked`。准备一个新的、本机私有且位于源运行时以外的绝对路径。确认源运行时使用上述标准目录布局，在源数据和文件复制期间保持所有写入者静止。下面的脚本仅读取源库；可用停机副本作为源。
2. 在同一台机器执行下列命令，传入实际源库名校验运行时配置。

```powershell
.\ops\rehearse-migration.ps1 -Runtime $rt -SourceDatabase $sourceDb -Destination $newPrivatePath -Exe (Resolve-Path -LiteralPath .\target\debug\aglibot.exe)
```

3. 脚本先拒绝进程环境中的任何 MONGO_* 覆盖值，再在系统临时目录的空 GUID 子目录探测 exe 的帮助协议。探测最多等待 10 秒，超时终止仍在运行的探测进程，在创建目标目录前退出。读取实际配置后，要求数据、工作和人设目录分别为 `data`、`work` 和 `mind`。随后备份源库，用 `--copy-to-empty` 恢复到随机的 `rehearsal_<GUID>` 库，复制配置、人设、工作目录和旧状态文件。副本使用独立的数据库名，关闭 QQ、去除聊天渠道凭据。逐项比对备份和恢复打印的集合 ID、计数和摘要。预检、迁移及二次预检输出的 `episode_graph`、`active_episode_ids`、`review_fields`、`open_widen_ids` 计数和摘要应一致。以本次副本为准核对 Open Widen 数和导入补充数。CLI 内部还逐项比较审查字段和落库任务。
4. `rehearse-startup` 在指定副本上打开存储并初始化模型、控制面、人物和任务看板。它跳过聊天渠道连接、Telegram 错误报告和后台工作，在就绪日志处退出。脚本内部核对日志，仅回显计数、摘要和 ID。成功时最后一行是副本库 ID。彩排目录含配置凭据、备份和私有文件，验收后由主人处置。

### 单独启动

`ops/start-bot.ps1 -Runtime $rt [-Restart]` 校验指针和可执行文件 SHA-256，通过 WMI 启动。部署就绪检查按启动器 PID 和映像识别服务，写回最终子进程 PID。启动器 PID、服务 PID、映像和新日志路径记录在 `data/logs/current.json`。bot 在控制台和 `AGLI_LOG_FILE` 同步记录日志。单独启动脚本不会执行部署事务。

## 表情包页面

`ops/start-stickers-web.ps1 -Runtime <根> [-Port 8790] [-Restart]` 按指针选择独立 exe 或旧版子命令，监听所有网卡，只接受本机和局域网（私有地址）的连接，没有登录：同一局域网里的任何人都能查看、修改和删除。局域网访问还需要放行防火墙的这个端口。pid 记在 `<根>/data/logs/stickers-web.json`。它是单独的进程，没有窗口，bot 重启时页面照常可用；`deploy.ps1` 先重启并验收贴纸页，再启动 bot，机器重启后要手动再跑一次这个脚本。

提示词改了以后，可以在设好 `AGLI_ROOT` 的情况下运行 `aglibot stickers-recaption`，按当前提示词重新描述所有使用中的表情包。它同时跑 10 个描述调用，只改描述类文字，不改状态和范围，并会覆盖页面上手改过的描述。中断后加 `--skip <上次的输出文件>` 可以跳过已完成的。

向量依赖本机的 Ollama：要在运行，并已 `ollama pull bge-m3`，否则向量排队等待，聊天不受影响。

## config 的两份

源码仓库的 `config/` 是默认值和评审对象。运行时的 `config/` 是在线实际生效的一份，可以有人设相关的差异，比如别名、固定模型。改了仓库里的 config 并不会影响在线 bot；要上线，就在运行时那份里改。每次部署打印的差异列表就是用来发现两份是否漂移的。

L4 的文件系统权限隔离（DESIGN 第 6 节）尚未实现：运行时根目前只是另一个目录，还没有 ACL 限制。
