---
id: n-agli-dec-freeze-fail-closed
graph_id: default
version: 3
title: 'Freeze fails closed: unreadable flag starts frozen; /freeze stops work before
  persisting'
kind: decision
state: proposed
in_graph: true
summary: '冻结失败时保持冻结：读不到标志就冻结启动；/freeze 先在本进程关准入、停任务，再写库；两个入口共用 freeze()。Freeze fails
  closed: an unreadable flag starts frozen; /freeze closes admission and stops jobs
  before persisting; both entry points share freeze().'
created_at: '2026-11-30T16:19:46Z'
updated_at: '2026-11-30T16:20:24Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 109
---
Problem (R04). A failed or non-boolean read of the frozen flag started the bot unfrozen. /freeze waited on the admission lock and a successful Mongo write before stopping anything.

Decision (Opus, 2026-11-30, approved scope for Sol). frozen_at_start: a missing key means not frozen; true or false is used as is; anything else, or a read error, starts frozen and reports E1004. freeze() swaps the flag, stops jobs, takes the admission lock, re-asserts the flag, stops jobs again, then persists. A persistence failure is reported, not rolled back. Unfreeze persists first, then clears the flag.

Accepted residuals. A freeze followed by an unfreeze may end up frozen, regardless of message order. This leans toward safety and is the same class as R03 (#111). admit_job got an unreported fast-path frozen check before the lock; it is harmless.
