---
id: n-agli-dec-dropped-terminal
graph_id: default
version: 5
title: Dropped is a terminal task state; late job events cannot revive or deliver
  it
kind: decision
state: proposed
in_graph: true
summary: 'Dropped 是任务终态：迟到的 JobDone、/stop 或 /freeze 收尾、看门狗事件都不能改它，也不能投递它的结果。Dropped
  is terminal: late JobDone, /stop or /freeze cleanup and watchdog events can neither
  change it nor deliver its results.'
created_at: '2026-11-30T16:19:47Z'
updated_at: '2026-11-30T16:27:02Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 118
---
Problem. Sol found (2026-12-01) that a worker can claim completion and queue JobDone just before /drop. stop_one then returns None, and the late on_job_done overwrites Dropped with Done or Waiting and may deliver the result. Queued /stop or /freeze cleanup and watchdog events can write Waiting the same way.

Decision (Opus, 2026-12-01, approved scope for Sol). on_job_done still unregisters the job and then ignores the outcome of a Dropped task. on_control_event skips Dropped tasks. on_job_watchdog returns early. /drop writes Dropped even when stop_one returns None. Code anchors get added when #118 merges.
