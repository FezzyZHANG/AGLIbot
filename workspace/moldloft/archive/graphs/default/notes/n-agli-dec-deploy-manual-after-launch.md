---
id: n-agli-dec-deploy-manual-after-launch
graph_id: default
version: 5
title: Deploy restores the database automatically only before release services launch
kind: decision
state: proposed
in_graph: true
summary: 部署只在启动新版本服务之前自动恢复数据库；一旦进入 launching 阶段，失败只保留现场、提示手动 -Rollback。Deploy auto-restores
  the database only before release services launch; after the launching phase, failures
  keep the scene and point to a manual -Rollback.
created_at: '2026-11-30T16:19:45Z'
updated_at: '2026-11-30T16:20:57Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 104
- relation: relates
  target_type: ticket
  target_id: 105
---
Problem. After the new bot or sticker page starts, it can accept writes before the script records readiness. Any automatic restore after that point can erase acknowledged writes. The independent review found this window three times in a row (A03, then F01/F02/F06).

Decision (Opus, 2026-11-30, review round 3). The phase is persisted as launching before the first service starts. Failures before that (backup, migrate, verify, pointer switch) restore the checkpoint automatically. Failures from launching onwards keep the transaction marker and print the -Rollback command with a warning that writes after the checkpoint are lost.

Consequence. Do not use the sticker page during a deploy. A manual rollback can leave sticker records without files. Evidence: n-agli-ev-release-rehearsal-20261130.
