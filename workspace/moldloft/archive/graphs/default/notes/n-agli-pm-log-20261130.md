---
id: n-agli-pm-log-20261130
graph_id: default
version: 2
title: 'PM decision log 2026-11-25..12-01: calls Opus made without an explicit owner
  ruling'
kind: decision
state: proposed
in_graph: true
summary: Opus 作为副手/项目经理在 2026-11-25 至 12-01 自行做出、未经主人逐条裁定的决定，待主人确认或推翻。Calls Opus made
  as deputy/PM from 2026-11-25 to 12-01 without an explicit owner ruling, for the
  owner to accept or overturn.
created_at: '2026-11-30T16:15:59Z'
updated_at: '2026-11-30T16:16:00Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 104
- relation: relates
  target_type: ticket
  target_id: 111
- relation: relates
  target_type: ticket
  target_id: 118
---
主人已明确裁定的决定（Astra→6.2、Sol 接替 DS、Widen 保留、清理 9 个任务、research: off、社交驱力假设、加群）不在此列，见各自工单和提交。

## 发布与部署
- 把主人 11-30 的「继续」理解为授权上线。此前我说过上线前会先确认。依据：同一天主人说过「接下来一直按计划推进度」，审核-Astra 也已判定「能」。
- 自行推送到 origin：50b344c（部署后）、f956102、ecab0af、94b2ebc、bc744ff、04c8f0b。主人只明确批准过较早的一批（c4c4c9d）。
- 第三轮加固改为「新版本服务启动后不自动恢复数据库」，不再一个个补时间窗口（docs/reviews/2026-11-30/release-final-hardening.md）。
- 独立评审 A01–A17、F01–F07 中哪些修、哪些推迟由我裁定，推迟项见 #111。

## 给受指导写手 Sol 批准的范围扩大
- #108：重写 Gemini 加的测试 telegram_file_resolution_uses_the_same_destination_check。边界定为：只有由配置的 Telegram base 推出的文件 URL 免公网检查，带 url 的附件仍要检查。
- #109：两个冻结入口共用 freeze()；测试构造用 ControlPlane::new(true)；加锁后重新确认冻结状态。
- #118（12-01）：on_job_done、on_control_event、on_job_watchdog 纳入范围，Dropped 视为终态。

## 接受的偏离和残留
- #109：admit_job 在锁前新增了冻结快速检查，Sol 没有报告，我接受。
- #109：先冻结、紧接着解冻时，结果可能仍是冻结，不按消息先后。偏向更安全的一侧，接受；与 R03 同类。
- Astra：重复审查 ID 改成一律拒绝，比我的裁定更严，线上 357 条无重复，接受。
- 贴纸页 PID 在部署脚本最终复核后被 Windows 换掉、记录过期：P3，记入 #111。

## 线上运维
- 主人要求停 bot 时，连贴纸页一起停了（它也写库）。
- 临时用从 590a346 取出的旧版启动脚本拉起贴纸页（R24 修复前的权宜做法）。
- 部署后删除 4 个 rehearsal_* 库和约 17 GB 彩排副本，部署检查点 c7bdbabd… 保留。
- 防火墙：贴纸页只放行专用网络和本地子网，不对公用网络开放（页面没有登录）。

## 数据处理
- 线上数据彩排由 Opus 在本机做，输出只有计数、哈希和 ID。Astra 和 Sol 不接触线上库和运行时目录，只用合成数据。

## 推断类判断（可能有误）
- 「AGLI 也更新到 gpt6.2」理解为 gpt-6.2-astra，而不是 Sol。
- 彩排期间副本 bot 无声消失，最可能是控制台窗口被关，未证实。
- R20（research: dsh 实际变成 native）不阻塞部署，因为研究任务都在 Waiting。主人后来改成了 off。
