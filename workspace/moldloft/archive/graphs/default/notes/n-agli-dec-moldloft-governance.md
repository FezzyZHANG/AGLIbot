---
id: n-agli-dec-moldloft-governance
graph_id: default
version: 6
title: 'Moldloft governance workflow: Director proposed re-scoping, default pre-push
  gate, and anchor hygiene'
kind: decision
state: proposed
in_graph: true
summary: '主人 2026-12-01 确认四项 Moldloft 治理规范方向：优先通用版本合入 AGLIbot、允许 Director 基于项目理解和精神领会挂
  proposed 决策实施边界重定位与范围扩大、默认启用 pre-push 只读门禁、同步修复存量锚点。待审阅最终变更后转为 accepted。 Owner approved
  four Moldloft governance directions on 2026-12-01: universal standard in AGLIbot,
  Director proposed decision authority for project-aligned boundary re-scoping/scope
  expansion, default pre-push read-only gate, and stale anchor repair. Pending final
  diff acceptance.'
created_at: '2026-11-30T17:01:55Z'
updated_at: '2026-11-30T17:02:51Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: note
  target_id: n-agli-dec-hands
- relation: relates
  target_type: ticket
  target_id: 121
---
Problem. Prior root AGENTS.md documented only Moldloft CLI usage with no lifecycle gates, no
decision/assumption discipline, and no automated verification. In practice, 63 of 113 Git anchors
were stale (34 drifted, 22 moved, 7 missing), 22 tickets duplicated the same AGENTS.md policy pin,
and unlogged decisions accumulated until retrospective logs.

Decision (2026-12-01, owner directional approval; state=proposed pending final diff acceptance):
1. Universal workflow standard (`docs/MOLDLOFT_WORKFLOW.md`) merged into AGLIbot with a repository-specific
   binding profile and concise red-line gates in root `AGENTS.md`.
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
