# 发布迁移字面量清单

本清单以 c4c4c9d 为基线。首轮逐行表对应 26acd5a；本次修订按下表函数定位。相同用途的值共用解释，末节按文件列出实际出现位置，包括改动行沿用的名称、格式串、测试数据和错误文案。

## 最后一轮（基线 `9edac8d`）

下表覆盖最终加固及复审指出的漏项。其后两轮清单保留对应基线的历史行为和行号。

| 行为值或位置 | 用途及固定原因 |
|---|---|
| `launching`，deploy.ps1 的指针切换后 | 新服务启动前最后一个持久化阶段。写成功后只允许人工回滚。旧的 `starting-page`、`starting-bot`、`bot-ready` 仅见于历史事务。 |
| `Rollback discards database writes made after the checkpoint.`、`$_; inspect services or use -Rollback $checkpoint. $rollbackWarning` | release-transaction.ps1 和 deploy.ps1 的操作员提示。人工覆盖前用 Write-Warning 输出，启动后发生错误时随错误返回。 |
| `prepared`、`data/deploy-transaction.json`、写透缓冲 `4096` 字节、同目录 `$temp.previous` | Set-Phase 首次写入有效标记，再通过实际 File.Replace 替换同一路径；后续阶段直接替换。既有 `CreateNew`、`Write`、`WriteThrough` 为 .NET 文件接口。 |
| `Cargo.toml`、`target`、`debug\aglibot.exe`、`maintenance.exe`、`"--preflight"`、`maintenance tool build failed` | Build-Maintenance 始终从部署脚本的上一级目录离线构建。部署将工具保存到检查点，自动恢复用该副本；人工 -Rollback 重新从脚本 checkout 构建。带双引号的协议串只用于 A10 源码能力判断。 |
| 系统临时目录 `[IO.Path]::GetTempPath()` 下的 `[Guid]::NewGuid()` 子目录、`AGLI_ROOT` | rehearse-migration.ps1 将空目录同时设为探测根和工作目录，隔离旧程序；路径随操作系统和本次运行而变。 |
| `10000` 毫秒、`0`、`rehearsal capability probe timed out`、`MONGO_*`、`remove process MONGO_* overrides before rehearsal` | 彩排只为本地 help 进程和输出管道保留 10 秒；剩余等待时间下限为零。拒绝所有 Mongo 环境覆盖，避免源地址或库名被继承。 |
| UTF-8 无 BOM | 发布清单、候选指针、标记使用 `[Text.Encoding]::UTF8.GetBytes`；已有指针逐字节备份。启动回执使用 .NET WriteAllText 的默认 UTF-8 或显式 `New-Object Text.UTF8Encoding $false`。彩排生成的 .env 和 channels.yaml 同样不带 BOM，避免首字段出现隐藏字节。 |
| `Name='aglibot.exe'`、`ProcessId=$($bot.pid)`、`ProcessId=$($page.pid)`、`Listen`、`http://127.0.0.1:$($page.port)/`、HTTP `200`、`final service verification failed` | 启动器过滤 bot 映像；Confirm-Services 在替换 PID 的 HTTP 请求和回执写入结束后重新检查两个服务和监听者。 |
| `review_fields`、`reviews`、`record`、`_id`、`duplicate review ID` | 审查回执按逻辑 ID 排序，使用完整 ReviewItem 的序列化表示：`id`、`ts`（毫秒）、`category`、`subject`、`detail`、`verdict`、`status`、`payload`、`notified`、`urgent`、`pushed`。每个逻辑 ID 只能占一份物理文档，去重会改变快照计数。 |
| 仅测试，migrate.rs 与 snapshot.rs | `reviews`、`media` 为被测集合；`duplicate` 为故意冲突的物理键；`record`、`_id`、`_order`、`7_i64` 为旧包装字段及合成顺序；`1` 纳秒测试毫秒截断。`fixture_key`、`fixture_key_1`、`prepareUnique`、`collMod`、`index`、`v`、`key`、`name`、`n`、`n_1`、索引版本 `2` 和方向 `1` 取自普通或不可完整建模的测试索引。 |
| 仅测试，ops/tests/release-review.ps1 | `9edac8d`、`reviewed` 为独立复审基线；`before` 仍取 `26acd5a`。`receipt-write`、`exit-during-http`、`replace-denied`、`rehearsal-env`、`slow-help`、`checkout-tool` 分别测试回执、复核、文件系统、环境、超时、工具来源。 |
| 同上，仅测试 | `PROBE_DENIED`、`PROBE_BOT_EXITED`、`1`、`stop writers`、`REPLACE_CALL`、`missing replacement call` 为故障注入与观测。真实占用文件时禁止删除或独占写入；`fixture-invalid-url` 是假地址；`.pid` 记录帮助进程，`14000` 毫秒使其超过 10 秒上限；追加字节 `0` 用于区别两份 PE 的 SHA-256，`--manifest-path` 识别脚本 checkout 的构建。测试用 PID 31 是 bot，32/52 是贴纸页原/新 PID，41/42 是启动器。 |
| DEPLOY.md 的单独恢复命令 | `AGLI_EXPECT_DATABASE` 由执行者填写并核实的 `$expectedDb` 提供；`expected database is required` 拦截缺少库名；`maintenance build failed`、`restore failed` 用于示例的退出码检查。 |

## 独立评审修订

下表的函数名可在当前源码中直接定位。文末逐行索引保留首轮提交 `26acd5a` 的行号。

| 位置 | 行为值 | 用途及固定原因 |
|---|---|---|
| deploy.ps1、release-transaction.ps1、两个启动脚本 | `data/deploy-transaction.json`、`checkpoint.json`、`maintenance.log`、`AGLI_DEPLOY_TRANSACTION` | 活动事务、持久化回滚资料、维护命令私有日志及启动通行值。均属于运维脚本之间的协议。 |
| deploy.ps1、Set-Phase、Restore-Checkpoint | `id`、`checkpoint`、`phase`、`had_previous`、`previous_sha256`、`candidate_sha256`、`maintenance_sha256` | 事务 ID 使用检查点 GUID，前一次无发布时旧摘要为 null。实际回滚依据明确记录的布尔字段。 |
| 同上 | `prepared`、`backup`、`migrating`、`switching`、`starting-page`、`starting-bot`、`bot-ready`、`restoring`、`restarting-old`、`manual-rollback` | 持久化阶段和人工回滚入口状态。备份完成标记缺失时只有已知尚未改库的阶段能按原库重新启动。bot-ready 之后由主人决定恢复。 |
| Invoke-Maintenance、Expected-Database | `preflight`、`offline-preflight`、`backup`、`apply`、`verify`、`restore`、`$phase $code`、`MONGO_*`、`MONGO_DATABASE`、`AGLI_EXPECT_DATABASE` | 日志阶段和退出回执。读运行时 .env 唯一的库名，支持 export、引号和行尾注释，传给全部维护调用。 |
| Write-Durable、snapshot.rs 中的 write_synced | `4096`、`$temp.previous`、`complete`、`manifest.bson`、`manifest.sha256` | 4096 为文件流缓冲区字节数；写透和 Flush(true) 或 sync_all 承担当盘持久化。替换使用同目录临时文件与临时旧副本。 |
| rehearse-migration.ps1、migrate.rs | `migrate-bson --help`、`--preflight`、`--copy-to-empty`、`rehearse-startup`、`--check-rehearsal-layout`、`AGLI_*`、`MONGO_*`、`data`、`work`、`mind` | 空根能力检查屏蔽继承的运行时与数据库环境。布局命令使用应用配置解析器，在连接前检查三个目录。 |
| migrate.rs、snapshot.rs、followups.rs | `admin`、`local`、`config`、`listIndexes`、`_id`、`record`、`reviews`、`kv`、`{name}: {count} legacy / {total} physical`、`ts`、本年及年份 ±1 | Mongo 系统库禁用，索引命令使用驱动游标。旧审查逐字节比较 record 的源 JSON，原生记录比较去掉物理键的 BSON。审查回执的时间单位为毫秒。月份识别采用本地时间，取与任务创建时间最接近的有效候选年。 |
| ops/tests/release-review.ps1、tests/migration_cli.rs、Rust 的测试模块 | 仅测试。基线 `26acd5a`，临时前缀 `rr-` 和八位 GUID，`fixture.exe`、`PROBE_TRACE`、`PROBE_CASE`、`MONGO_FIXTURE`、`fixture`、`alternate`、`invalid`、`unused`、`fixture-private-error`、PID 31/32/41/42/52、端口 8888、退出码 7/8/9、`fixture_key_1`、`prepareUnique`、跨年样本 2026/2027 | 全部用于故障注入、观测探针或确定性的断言。final-replaced、replacement HTTP 和 PID 52 模拟同一启动器替换贴纸子进程。场景名及结果在[复审报告](release-review-followup.md)中。 |

### 完整 HELP 文本

```text
aglibot migrate-bson [--preflight | --dry-run | --apply | --legacy-check | --check-rehearsal-layout | --backup DIR | --restore DIR | --copy-to-empty DIR]
--preflight is read-only: exit 0 ready, 3 migration needed, 1 error.
--legacy-check requires legacy or empty storage. --restore replaces the configured database from its matching backup; --copy-to-empty restores to an empty database. Stop all writers for backup, apply and restore.
--check-rehearsal-layout checks source directories before a copy. Use rehearse-startup on the copy.
```

### 修订涉及的诊断文案

下列字符串用于终止当前操作或指向人工恢复，由所属代码维护。变量在运行时替换。

- `ops/deploy.ps1`　`unfinished deployment; use -Rollback $($active.checkpoint)`、`checkpoint transaction mismatch`、`native target lacks --preflight`、`$failure; inspect services or use -Rollback $checkpoint`、`deployment failed: $failure | recovery failed: $_; use -Rollback $checkpoint`。
- `ops/release-transaction.ps1`　`missing SHA-256`、`SHA-256 mismatch: $path`、`deployment in progress; use deploy.ps1 -Rollback $($active.checkpoint)`、`remove process MONGO_* overrides before deployment`、`invalid runtime MONGO_DATABASE`、`expected one runtime MONGO_DATABASE`、`$phase failed ($code)`、`final service verification failed`、`missing had_previous in checkpoint`、`incomplete checkpoint`。
- `ops/rehearse-migration.ps1`　`unsupported rehearsal executable`。
- `ops/start-bot.ps1`　`release executable changed since it was recorded: $($release.exe)`、`AGLI is already running; stop the intended instance explicitly before another start.`。
- `src/store/migrate.rs`、`src/store/snapshot.rs`　`reserved database`、`unsupported rehearsal directory layout`、`conflicting review IDs`、`unexpected duplicate reviews`、`physical document count changed in {name}`、`review verification failed`、`unrepresented listIndexes field`。

## 相对 26acd5a 新增的源码字面值索引

同一文件内的重复值在首次新增位置列出。运维值用途见前表；测试字符串、路径和故障码用于对应断言。命令行的完整帮助单列在上方。

### ops/deploy.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 29 | <code>'deploy-transaction.json'</code> | 运维或存储协议 |
| 31 | <code>$env:AGLI_EXPECT_DATABASE</code> | 运维或存储协议 |
| 32 | <code>$env:AGLI_DEPLOY_TRANSACTION</code> | 运维或存储协议 |
| 40 | <code>"unfinished deployment; use -Rollback $($active.checkpoint)"</code> | 运维或存储协议 |
| 46 | <code>'checkpoint.json'</code> | 运维或存储协议 |
| 48 | <code>'checkpoint transaction mismatch'</code> | 运维或存储协议 |
| 49 | <code>'manual-rollback'</code> | 运维或存储协议 |
| 70 | <code>'src\store\migrate.rs'</code> | 运维或存储协议 |
| 72 | <code>'"--preflight"'</code> | 运维或存储协议 |
| 73 | <code>'native target lacks --preflight'</code> | 运维或存储协议 |
| 126 | <code>'maintenance.exe'</code> | 运维或存储协议 |
| 128 | <code>'previous.json'</code> | 运维或存储协议 |
| 139 | <code>'prepared'</code> | 运维或存储协议 |
| 145 | <code>'preflight'</code> · <code>'--legacy-check'</code> | 运维或存储协议 |
| 146 | <code>'--preflight'</code> · <code>3</code> | 运维或存储协议 |
| 151 | <code>'backup'</code> | 运维或存储协议 |
| 152 | <code>'--backup'</code> · <code>'database'</code> | 运维或存储协议 |
| 153 | <code>'complete'</code> | 运维或存储协议 |
| 154 | <code>'migrating'</code> | 运维或存储协议 |
| 155 | <code>'offline-preflight'</code> | 运维或存储协议 |
| 158 | <code>'apply'</code> · <code>'--apply'</code> | 运维或存储协议 |
| 160 | <code>'verify'</code> | 运维或存储协议 |
| 162 | <code>'switching'</code> | 运维或存储协议 |
| 165 | <code>'starting-page'</code> | 运维或存储协议 |
| 167 | <code>'starting-bot'</code> | 运维或存储协议 |
| 174 | <code>'bot-ready'</code> · <code>"$failure; inspect services or use -Rollback $checkpoint"</code> | 运维或存储协议 |
| 175 | <code>"deployment failed: $failure &#124; recovery failed: $_; use -Rollback $checkpoint"</code> | 运维或存储协议 |

### ops/rehearse-migration.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 15 | <code>'migrate-bson --help'</code> | 运维或存储协议 |
| 22 | <code>'MONGO_*'</code> · <code>'AGLI_*'</code> | 运维或存储协议 |
| 32 | <code>'unsupported rehearsal executable'</code> | 运维或存储协议 |
| 65 | <code>'--check-rehearsal-layout'</code> | 运维或存储协议 |

### ops/release-transaction.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 63 | <code>'starting-bot'</code> · <code>'bot-ready'</code> | 运维或存储协议 |
| 95 | <code>"$path.$([Guid]::NewGuid())"</code> | 运维或存储协议 |
| 96 | <code>4096</code> | 运维或存储协议 |
| 108 | <code>'missing SHA-256'</code> | 运维或存储协议 |
| 113 | <code>"SHA-256 mismatch: $path"</code> | 运维或存储协议 |
| 118 | <code>'stickers_web_exe'</code> | 运维或存储协议 |
| 124 | <code>'data\deploy-transaction.json'</code> | 运维或存储协议 |
| 127 | <code>$env:AGLI_DEPLOY_TRANSACTION</code> | 运维或存储协议 |
| 128 | <code>"deployment in progress; use deploy.ps1 -Rollback $($active.checkpoint)"</code> | 运维或存储协议 |
| 139 | <code>'MONGO_*'</code> · <code>'remove process MONGO_* overrides before deployment'</code> | 运维或存储协议 |
| 140 | <code>'.env'</code> | 运维或存储协议 |
| 141 | <code>'^\s*(?:export\s+)?MONGO_DATABASE\s*=\s*(?:"([^"$]+)"&#124;''([^'']+)''&#124;([^\s#$''"]+))\s*(?:#.*)?$'</code> | 运维或存储协议 |
| 142 | <code>"$($Matches[1])$($Matches[2])$($Matches[3])"</code> | 运维或存储协议 |
| 143 | <code>'^\s*(?:export\s+)?MONGO_DATABASE\s*='</code> · <code>'invalid runtime MONGO_DATABASE'</code> | 运维或存储协议 |
| 145 | <code>'expected one runtime MONGO_DATABASE'</code> | 运维或存储协议 |
| 150 | <code>'maintenance.log'</code> | 运维或存储协议 |
| 153 | <code>2</code> | 运维或存储协议 |
| 156 | <code>"$phase $code"</code> | 运维或存储协议 |
| 157 | <code>"$phase failed ($code)"</code> | 运维或存储协议 |
| 168 | <code>'final service verification failed'</code> | 运维或存储协议 |
| 169 | <code>"ProcessId=$($bot.pid)"</code> | 运维或存储协议 |
| 170 | <code>"ProcessId=$($child.ProcessId)"</code> | 运维或存储协议 |
| 186 | <code>'missing had_previous in checkpoint'</code> | 运维或存储协议 |
| 192 | <code>'complete'</code> | 运维或存储协议 |
| 193 | <code>'prepared'</code> · <code>'backup'</code> · <code>'restarting-old'</code> · <code>'incomplete checkpoint'</code> | 运维或存储协议 |
| 194 | <code>'restoring'</code> | 运维或存储协议 |
| 196 | <code>'restore'</code> · <code>'--restore'</code> | 运维或存储协议 |

### ops/start-bot.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 9 | <code>'release-transaction.ps1'</code> | 运维或存储协议 |
| 37 | <code>'\'</code> · <code>'\s+stickers-web(?:\s&#124;$)'</code> | 运维或存储协议 |

### ops/start-stickers-web.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 10 | <code>'release-transaction.ps1'</code> | 运维或存储协议 |

### ops/tests/release-review.ps1

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 4 | <code>'..\..'</code> | 仅测试 |
| 11 | <code>"target\rr-"</code> · <code>0</code> · <code>8</code> | 仅测试 |
| 17 | <code>"AGLI_ROOT"</code> | 仅测试 |
| 18 | <code>1</code> | 仅测试 |
| 19 | <code>"PROBE_TRACE"</code> · <code>" "</code> · <code>"AGLI_EXPECT_DATABASE"</code> | 仅测试 |
| 20 | <code>"--help"</code> | 仅测试 |
| 21 | <code>"PROBE_CASE"</code> · <code>"wrong-exe"</code> | 仅测试 |
| 22 | <code>"--preflight --copy-to-empty rehearse-startup"</code> | 仅测试 |
| 24 | <code>"--check-rehearsal-layout"</code> | 仅测试 |
| 26 | <code>"--preflight"</code> · <code>"double-failure"</code> · <code>3</code> | 仅测试 |
| 27 | <code>"--apply"</code> | 仅测试 |
| 28 | <code>"--restore"</code> · <code>9</code> | 仅测试 |
| 29 | <code>"stderr"</code> · <code>"fixture-private-error"</code> · <code>7</code> | 仅测试 |
| 34 | <code>'fixture.exe'</code> | 仅测试 |
| 35 | <code>'deploy.ps1'</code> · <code>'release-transaction.ps1'</code> · <code>'start-bot.ps1'</code> · <code>'start-stickers-web.ps1'</code> · <code>'rehearse-migration.ps1'</code> | 仅测试 |
| 36 | <code>'before'</code> · <code>'after'</code> | 仅测试 |
| 37 | <code>"$v\ops"</code> | 仅测试 |
| 42 | <code>"26acd5a:ops/$name"</code> | 仅测试 |
| 43 | <code>'missing baseline'</code> | 仅测试 |
| 45 | <code>"ops\$name"</code> | 仅测试 |
| 48 | <code>'marker'</code> · <code>'start-bot'</code> · <code>'start-page'</code> · <code>'page-fails'</code> · <code>'final-fails'</code> · <code>'final-port'</code> · <code>'final-image'</code> · <code>'final-replaced'</code> · <code>'interrupted-backup'</code> · <code>'old-hash'</code> · <code>'previous-lost'</code> · <code>'ambient'</code> · <code>'pin'</code> · <code>'bare-native'</code> · <code>'custom-layout'</code> · <code>'other-bot'</code> · <code>'stderr'</code> · <code>'brackets'</code> · <code>'double-failure'</code> · <code>'wrong-exe'</code> · <code>'success'</code> | 仅测试 |
| 53 | <code>"root [$v]"</code> · <code>"root $v"</code> | 仅测试 |
| 54 | <code>"$scenario\$folder"</code> | 仅测试 |
| 55 | <code>"$scenario-$v.log"</code> | 仅测试 |
| 57 | <code>"$scenario-$v.err"</code> | 仅测试 |
| 58 | <code>'-NoProfile'</code> · <code>'-ExecutionPolicy'</code> · <code>'Bypass'</code> · <code>'-File'</code> · <code>'-Case'</code> · <code>'-Suite'</code> · <code>'-Version'</code> · <code>'-Root'</code> | 仅测试 |
| 60 | <code>"$scenario $v"</code> | 仅测试 |
| 63 | <code>'fixture-private-error'</code> · <code>"stderr exposure mismatch: $v"</code> | 仅测试 |
| 66 | <code>"PASS $scenario (26acd5a / working tree)"</code> | 仅测试 |
| 68 | <code>"probe failures: $failures; see $Suite"</code> | 仅测试 |
| 72 | <code>"$Version\ops"</code> | 仅测试 |
| 74 | <code>'ops'</code> | 仅测试 |
| 77 | <code>'data'</code> | 仅测试 |
| 78 | <code>$env:TEMP</code> · <code>'temp'</code> | 仅测试 |
| 79 | <code>$env:PROBE_TRACE</code> · <code>'trace'</code> | 仅测试 |
| 80 | <code>$env:PROBE_CASE</code> | 仅测试 |
| 81 | <code>'MONGO_*'</code> | 仅测试 |
| 82 | <code>$env:AGLI_DEPLOY_TRANSACTION</code> | 仅测试 |
| 83 | <code>$env:AGLI_EXPECT_DATABASE</code> | 仅测试 |
| 84 | <code>$env:AGLI_ROOT</code> | 仅测试 |
| 86 | <code>'source'</code> | 仅测试 |
| 87 | <code>'runtime.json'</code> | 仅测试 |
| 88 | <code>'.env'</code> · <code>'MONGO_DATABASE=fixture'</code> | 仅测试 |
| 89 | <code>'config\runtime.yaml'</code> · <code>'data_dir: alternate'</code> | 仅测试 |
| 91 | <code>'old\aglibot.exe'</code> | 仅测试 |
| 96 | <code>'release.json'</code> | 仅测试 |
| 97 | <code>'old'</code> | 仅测试 |
| 98 | <code>'deploy-transaction.json'</code> | 仅测试 |
| 100 | <code>'interrupted'</code> · <code>'fixture-checkpoint'</code> | 仅测试 |
| 102 | <code>$env:MONGO_FIXTURE</code> · <code>'unexpected'</code> | 仅测试 |
| 107 | <code>'rev-parse'</code> · <code>'target'</code> | 仅测试 |
| 108 | <code>'add'</code> | 仅测试 |
| 109 | <code>2</code> | 仅测试 |
| 110 | <code>'"--preflight"'</code> | 仅测试 |
| 111 | <code>'src\store\migrate.rs'</code> | 仅测试 |
| 117 | <code>'metadata'</code> | 仅测试 |
| 118 | <code>'{"packages":[{"targets":[{"name":"aglibot","kind":["bin"]},{"name":"stickers-web","kind":["bin"]}]}]}'</code> | 仅测试 |
| 120 | <code>'--target-dir'</code> | 仅测试 |
| 121 | <code>'release\aglibot.exe'</code> · <code>'release\stickers-web.exe'</code> · <code>'debug\aglibot.exe'</code> | 仅测试 |
| 130 | <code>"Name='aglibot.exe'"</code> | 仅测试 |
| 131 | <code>'unrelated\aglibot.exe'</code> · <code>'bot'</code> | 仅测试 |
| 133 | <code>'^(ParentProcessId&#124;ProcessId)=(\d+)$'</code> | 仅测试 |
| 135 | <code>31</code> · <code>32</code> · <code>41</code> · <code>42</code> · <code>52</code> | 仅测试 |
| 136 | <code>'ProcessId=32'</code> | 仅测试 |
| 139 | <code>'bot-ready'</code> | 仅测试 |
| 143 | <code>'ProcessId=31'</code> · <code>'wrong.exe'</code> | 仅测试 |
| 148 | <code>'fixture launcher reached'</code> | 仅测试 |
| 156 | <code>"replacement HTTP"</code> | 仅测试 |
| 158 | <code>200</code> | 仅测试 |
| 164 | <code>'data\release.json'</code> | 仅测试 |
| 166 | <code>'page'</code> | 仅测试 |
| 167 | <code>"$role $($release.commit)"</code> | 仅测试 |
| 168 | <code>'fixture page failure'</code> | 仅测试 |
| 169 | <code>'ready.log'</code> | 仅测试 |
| 170 | <code>'AGLI is up'</code> | 仅测试 |
| 172 | <code>8888</code> | 仅测试 |
| 173 | <code>'stickers-web.json'</code> · <code>'current.json'</code> | 仅测试 |
| 174 | <code>"data\logs\$name"</code> | 仅测试 |
| 181 | <code>"$Root-copy"</code> | 仅测试 |
| 188 | <code>'deploy-backups'</code> | 仅测试 |
| 189 | <code>'previous.json'</code> | 仅测试 |
| 190 | <code>'complete'</code> | 仅测试 |
| 192 | <code>'checkpoint.json'</code> | 仅测试 |
| 193 | <code>'missing material evidence'</code> | 仅测试 |
| 194 | <code>'backup'</code> | 仅测试 |
| 209 | <code>'*unfinished deployment*'</code> · <code>'bot target'</code> | 仅测试 |
| 210 | <code>'*-Rollback*'</code> | 仅测试 |
| 211 | <code>'*already running*'</code> | 仅测试 |
| 212 | <code>'*page failure*'</code> · <code>'bot old'</code> | 仅测试 |
| 213 | <code>'--restore'</code> · <code>'*incomplete checkpoint*'</code> | 仅测试 |
| 215 | <code>'replacement HTTP'</code> · <code>'logs\stickers-web.json'</code> | 仅测试 |
| 216 | <code>'*SHA-256 mismatch*'</code> | 仅测试 |
| 218 | <code>'*MONGO_*'</code> · <code>'--apply'</code> | 仅测试 |
| 219 | <code>'--preflight fixture '</code> | 仅测试 |
| 220 | <code>'*native target lacks*'</code> | 仅测试 |
| 221 | <code>'--check-rehearsal-layout'</code> · <code>'--backup'</code> | 仅测试 |
| 222 | <code>'*unsupported rehearsal*'</code> · <code>"--backup fixture $Root"</code> | 仅测试 |
| 226 | <code>'*preflight failed (7)*'</code> · <code>'maintenance.log'</code> | 仅测试 |
| 230 | <code>'*apply failed (8)*restore failed (9)*'</code> · <code>'*(9)*'</code> · <code>'*(8)*'</code> | 仅测试 |
| 231 | <code>'page target'</code> | 仅测试 |
| 233 | <code>"unexpected $Version $Case outcome [$errorText] trace [$trace]"</code> | 仅测试 |

### src/store/migrate.rs

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 86 | <code>"--check-rehearsal-layout"</code> | 运维或存储协议 |
| 102 | <code>"data"</code> | 运维或存储协议 |
| 103 | <code>"work"</code> | 运维或存储协议 |
| 104 | <code>"mind"</code> | 运维或存储协议 |
| 105 | <code>"unsupported rehearsal directory layout"</code> | 运维或存储协议 |
| 156 | <code>"admin"</code> · <code>"local"</code> · <code>"config"</code> | 运维或存储协议 |
| 157 | <code>"reserved database"</code> | 运维或存储协议 |
| 265 | <code>"{name}: {count} legacy / {total} physical"</code> | 运维或存储协议 |
| 364 | <code>"unexpected duplicate reviews"</code> | 运维或存储协议 |
| 375 | <code>"physical document count changed in {name}"</code> | 运维或存储协议 |
| 501 | <code>2026</code> · <code>12</code> · <code>31</code> · <code>"01-01"</code> · <code>2027</code> | 仅测试 |
| 502 | <code>"12-31"</code> | 仅测试 |
| 506 | <code>8</code> · <code>10</code> | 仅测试 |
| 511 | <code>"x"</code> | 仅测试 |
| 515 | <code>"- {date} 08:10 补充（qq / chat / 1）：x\n"</code> | 仅测试 |
| 653 | <code>"duplicate"</code> | 仅测试 |
| 654 | <code>7_i64</code> | 仅测试 |
| 656 | <code>"{json} "</code> | 仅测试 |
| 667 | <code>"$set"</code> | 仅测试 |
| 678 | <code>"one"</code> · <code>"two"</code> | 仅测试 |
| 685 | <code>"physical document count"</code> | 仅测试 |
| 691 | <code>"fixture_key"</code> | 仅测试 |
| 698 | <code>"collMod"</code> · <code>"index"</code> · <code>"name"</code> · <code>"fixture_key_1"</code> · <code>"prepareUnique"</code> | 仅测试 |
| 701 | <code>"unsupported-index"</code> | 仅测试 |
| 707 | <code>"unrepresented listIndexes field"</code> | 仅测试 |

### src/store/snapshot.rs

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 61 | <code>"unrepresented listIndexes field"</code> | 运维或存储协议 |
| 85 | <code>"listIndexes"</code> | 运维或存储协议 |
| 217 | <code>"v"</code> · <code>2</code> · <code>"key"</code> · <code>"name"</code> · <code>"n_1"</code> | 仅测试 |
| 219 | <code>"prepareUnique"</code> | 仅测试 |

### tests/migration_cli.rs

| 首次新增行 | 值 | 归属 |
|---:|---|---|
| 7 | <code>"CARGO_BIN_EXE_aglibot"</code> | 仅测试 |
| 8 | <code>"migrate-bson"</code> · <code>"--help"</code> | 仅测试 |
| 9 | <code>"AGLI_ROOT"</code> | 仅测试 |
| 15 | <code>"--preflight"</code> · <code>"--copy-to-empty"</code> · <code>"rehearse-startup"</code> | 仅测试 |
| 22 | <code>"admin"</code> · <code>"config"</code> · <code>"local"</code> | 仅测试 |
| 24 | <code>"--apply"</code> | 仅测试 |
| 26 | <code>"--dry-run"</code> | 仅测试 |
| 27 | <code>"--legacy-check"</code> | 仅测试 |
| 28 | <code>"--backup"</code> | 仅测试 |
| 29 | <code>"--restore"</code> | 仅测试 |
| 31 | <code>"--check-rehearsal-layout"</code> | 仅测试 |
| 35 | <code>"CARGO_MANIFEST_DIR"</code> | 仅测试 |
| 36 | <code>"MONGO_DATABASE"</code> | 仅测试 |
| 37 | <code>"MONGO_URL"</code> · <code>"invalid"</code> | 仅测试 |
| 39 | <code>"unused"</code> | 仅测试 |
| 43 | <code>"reserved database"</code> | 仅测试 |
| 60 | <code>"runtime.yaml"</code> | 仅测试 |
| 62 | <code>"data_dir"</code> · <code>"work_dir"</code> · <code>"mind_dir"</code> | 仅测试 |
| 65 | <code>"alternate"</code> | 仅测试 |
| 71 | <code>"fixture"</code> | 仅测试 |
| 73 | <code>"AGLI_EXPECT_DATABASE"</code> | 仅测试 |
| 80 | <code>"unsupported rehearsal directory layout"</code> | 仅测试 |

## 首轮字面量清单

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
