---
id: n-agli-dec-moldloft-governance
graph_id: default
version: 13
title: 'Moldloft governance workflow: Director proposed re-scoping, default pre-push
  gate, and anchor hygiene'
kind: decision
state: accepted
in_graph: true
summary: 主人 2026-12-01 确认 Moldloft 治理规范方向并要求按 RACI 拆分子文件降上下文消耗与幻觉：通用总览路由 + 分角色独立手册（owner-pm
  / director / implementer / proposer / anchors-and-gates）、Director 挂 proposed 边界重定位/扩范围、默认
  pre-push 门禁与存量锚点修复。主人 2026-12-01 已正式签字 accepted。 Owner approved Moldloft governance
  on 2026-12-01 and directed splitting the workflow into RACI role-scoped subfiles
  to reduce context load and role-bleed hallucination. Accepted by owner on 2026-12-01.
created_at: '2026-11-30T17:01:55Z'
updated_at: '2026-12-01T16:32:43Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: note
  target_id: n-agli-dec-hands
- relation: relates
  target_type: ticket
  target_id: 121
- relation: relates
  target_type: ticket
  target_id: 122
---
Problem. Prior root AGENTS.md documented only Moldloft CLI usage with no lifecycle gates, no
decision/assumption discipline, and no automated verification. In practice, 63 of 113 Git anchors
were stale (34 drifted, 22 moved, 7 missing), 22 tickets duplicated the same AGENTS.md policy pin,
and unlogged decisions accumulated until retrospective logs. Furthermore, a single monolithic
workflow file wasted agent context tokens and risked role bleed between Directors and Implementers.

Decision (2026-12-01, owner directional approval; state=proposed pending final diff acceptance):
1. RACI-split universal workflow: `docs/MOLDLOFT_WORKFLOW.md` acts as a compact router and project
   profile, delegating role-specific rules to isolated files under `docs/moldloft/` (`owner-pm.md`,
   `director.md`, `implementer.md`, `proposer.md`) plus on-demand `anchors-and-gates.md`. Root
   `AGENTS.md` routes each role directly to its single file to minimize context consumption and prevent
   role-bleed hallucinations.
2. Director autonomy with explicit declaration: Direct writers (Astra / Opus) are authorized to perform
   boundary re-scoping and scope expansion grounded in project understanding and alignment with the project's
   spirit, provided they immediately declare a `proposed` `decision` note linked to the ticket for Owner
   review at merge. Owner-only L4 boundaries still require explicit Owner sign-off first; directed writers
   (Sol) must still stop and escalate instead of widening scope.
3. Default `pre-push` enforcement: `.githooks/pre-push` invokes read-only `ops/check-moldloft.ps1 -Scope active`
   (enabled via `git config core.hooksPath .githooks`), blocking `drifted`/`missing` active anchors and
   unexported archive diffs while distinguishing verified historical baseline snapshots (short SHA cited in claim).
4. Anchor hygiene: consolidate global policy pins onto governing decision notes (`n-agli-dec-hands` and
   this note) rather than fanning them out across feature tickets; keep historical snapshots explicitly labeled.
