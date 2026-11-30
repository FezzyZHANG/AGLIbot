---
id: n-agli-dec-hands
graph_id: default
version: 4
title: 'Delegation: Claude Code is the owner''s; core code goes through Moldloft (DSH
  and gate clauses superseded 2026-11-23)'
kind: decision
state: accepted
in_graph: true
summary: '2026-11-23 部分被取代：DSH 条款见 n-agli-dec-research-native，闸门执行见 n-agli-dec-gate-retired；2026-11-25
  写手名单更新。Partly superseded 2026-11-23 (DSH clause, gate enforcement); writer list
  updated 2026-11-25.


  Claude Code 只归主人用，AGLI 不调用。DSH 是主要的可编程对象，常规研究、闲逛和工作区任务交给它；Codex 作为过渡路径保留。涉及核心代码的工作走
  Moldloft 辅助层：AGLI 只提交工单/提案，主人审阅后再动手。只有 Astra（gpt-6.2-astra）和 Opus 能直接写核心代码；Sol（gpt-6.2-sol）只能做由
  Astra 或 Opus 指导的良定义任务，deepseek-v4.1-flash-1017 搁置。


  Claude Code is reserved for the owner. DSH is the main programmable hand for routine
  research, browsing and workspace tasks; Codex stays as a transitional path. Core-code
  work goes through the Moldloft layer as reviewed tickets/proposals. Only Astra (gpt-6.2-astra)
  and Opus write core code directly; Sol (gpt-6.2-sol) only for well-defined tasks
  directed by Astra or Opus; deepseek-v4.1-flash-1017 is parked.'
created_at: '2026-11-23T05:36:44Z'
updated_at: '2026-11-30T17:02:48Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: note
  target_id: n-agli-dec-gate-retired
- relation: relates
  target_type: note
  target_id: n-agli-dec-research-native
- relation: relates
  target_type: note
  target_id: n-agli-dec-two-layer
- relation: relates
  target_type: ticket
  target_id: 22
- relation: relates
  target_type: ticket
  target_id: 25
- relation: relates
  target_type: ticket
  target_id: 26
---
Layers, from AGLI outward:

1. AGLI (persona) talks and dispatches; never executes (n-agli-dec-two-layer).
2. DSH is his main hand and the main programmable target (owner decision 2026-11-01): routine research, browsing and workspace tasks. Invoked as `dsh --profile <AGLI profile> headless` with the prompt on stdin, `--json` run events and `--session-id` to resume; each task kind's tool allowlist lives in a profile patch layer and must be enforced by DSH, not by the prompt. It runs isolated (separate user, WSL or container) and writes only in the task dir. Codex (subprocess, --sandbox workspace-write, --search) stays as a transitional path until DSH covers the same tasks; whether Codex is then reached through DSH is evaluated in #39. Only owner-approved tasks reach delegation; requests from others become review items.
3. Moldloft is the auxiliary layer for core code (src/, L3 and up): AGLI may file tickets and submit ticket/note proposals through Moldloft MCP, with evidence and a scoped spec. He gets no approval tool; the owner reviews and decides who implements.
4. Claude Code is the owner's tool. AGLI does not invoke the claude CLI at all; that quota and authority stay with the owner.

Core-code writer allowlist (enforced in delegation code, not by prompt):
- Astra (gpt-6-astra via Codex) and Opus (via the owner's Claude Code) may write core code directly, after owner approval of the Moldloft ticket.
- deepseek-v4.1-flash-1017 only for well-defined tasks, meaning tasks directed by an advanced model: Astra or Opus writes the plan, names files, interfaces and deciding tests, and reviews the diff before the owner sees it. On ambiguity the directed model stops and hands back.
- Any other model may read and propose, never write core code.
The working rule lives in the root AGENTS.md so every coding agent sees it.

Consequences: ticket 22 (re-enable claude for research) becomes removing the claude path from src/hands/delegate.rs. AGLI's hands only write in work/tasks/<id>/, so the allowlist is enforced where core code is actually changed: the evolution gate (ticket 26). The L3 row of DESIGN section 6 routes proposals through Moldloft review.

Update 2026-11-01: DSH replaces Codex as the main hand (#25). Token source and budget for DSH runs are the owner's call: n-agli-q-dsh-tokens.

Update 2026-11-23: superseded in part. Layer 2 (DSH as the main hand and programmable target) is replaced by n-agli-dec-research-native: research uses the native worker, parked for now, and DSH is closed. Enforcing the allowlist 'in the evolution gate (ticket 26)' is replaced by n-agli-dec-gate-retired: the owner upholds it by assigning writers and reviewing diffs. The rest stands: AGLI does not invoke claude, core code goes through Moldloft, and the writer allowlist lives in root AGENTS.md.

Update 2026-11-25 (owner decision): the writer list changes. Astra is now gpt-6.2-astra. Sol (gpt-6.2-sol via Codex) takes the directed-writer role under the same rules, and deepseek-v4.1-flash-1017 is parked until the owner restores it. AGLI's own Codex hands (hands.codex_model in config/runtime.yaml) also move to gpt-6.2-astra. Root AGENTS.md and DESIGN section 6 carry the current list (commit 2fdfe5f).
