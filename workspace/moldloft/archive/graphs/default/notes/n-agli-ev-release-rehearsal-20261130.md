---
id: n-agli-ev-release-rehearsal-20261130
graph_id: default
version: 2
title: Live-copy rehearsals of the 463363c release (counts and hashes only)
kind: evidence
state: recorded
in_graph: true
summary: 2026-11-30 在线上库副本上彩排 463363c 发布（只看计数和哈希），全部通过后上线 50b344c。Live-copy rehearsals
  of the 463363c release on 2026-11-30 (counts and hashes only), all passed before
  deploying 50b344c.
created_at: '2026-11-30T16:19:47Z'
updated_at: '2026-11-30T16:20:14Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 104
- relation: supports
  target_type: note
  target_id: n-agli-dec-deploy-manual-after-launch
---
Source database aglibot_xiaozhuang_20261103 with writers stopped. Opus ran everything locally; no worker touched live data.
- Backup and copy-to-empty: all 14 collections had identical counts and SHA-256 (messages 29958, episodes 808, reviews 357, media 2564, lessons 645, persons 200, relations 527, kv 247).
- Migration: episode source graph and active set (808) identical before and after; the full-record review receipt (357) identical; open_widen_ids 47 identical; 2 legacy followups.md imported as 3 unconsumed follow-ups (no reviewed_followups_bytes boundary existed).
- Not converted, kept intact: lessons, relations and groups stay in the legacy wrapped format (relevant to #112 and #114).
- Full deploy.ps1 on a live-copy runtime: 590a346 to 6d02f16 (normal startup, sticker 200), then -Rollback restored the pointer byte for byte and passed --legacy-check.
- Live deploy 590a346 to 50b344c at 2026-11-30 09:51 +08:00: same counts afterwards; checkpoint c7bdbabd-11d1-4ff0-aa4d-5c3866e07cca.
Copies were deleted after the deploy.
