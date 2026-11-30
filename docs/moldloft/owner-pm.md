# Moldloft Workflow — Owner / PM

> **Audience**: Product Owner / Project Manager. You hold final authority over product intent, L4 boundaries, `assumption` adoption, MCP proposal approval, and accepting or overturning `proposed` `decision` notes.

## 1. Core Accountabilities

1. **Define Intent & Boundaries**: Approve ticket priority, acceptance criteria, and any L4 / owner-only change (`config/`, security/privacy boundaries, irreversible live operations).
2. **Own Premise Alignment (`assumption` & `question`)**:
   - Explicitly `adopt` confirmed `assumption` notes (and re-adopt after edits) so downstream tickets clear `review_notes`.
   - Resolve blocking `open` `question` notes promptly and link the resulting `decision`.
3. **Review MCP Proposals & Director `proposed` Decisions**:
   - Inspect MCP `propose_changes` previews in the workbench (`待审提案`); amend text if needed, then `apply` or `reject` with a clear reason.
   - Review Directors' `proposed` `decision` notes (including boundary re-scoping and scope expansion) at merge: transition to `accepted` when aligned with project spirit, or overturn/revise cleanly.
4. **Approval SLA Commitment**: Rule on blocking `question` notes and proposals promptly so teams are never incentivized to bypass Moldloft. If ruling is delayed, instruct writers to switch to the next `ready` ticket rather than guessing.

## 2. Automatic Rejection Checklist (Code Review & Handoff)

Reject a diff or hand-back immediately without debating style if any item fails:
- Non-exempt core-code change lacks a `ready` Moldloft ticket (exemptions: [anchors-and-gates.md](anchors-and-gates.md#1-explicit-exemptions)).
- Scope expanded or behavior deviated without a Director `proposed` `decision` note (or prior Owner sign-off for L4).
- Landed architectural/boundary decision has no Git `file` anchor, or active/touched anchors report `drifted`/`missing`.
- Live Moldloft DB changed without exporting `workspace/moldloft/archive/`.
- Directed writer guessed past an ambiguity or stale `assumption` instead of stopping.

## 3. Weekly 10-Minute Hygiene Cadence

Run `ops/check-moldloft.ps1 -Scope all` once a week and track five health signals:

| Metric | Target | Action if Off-Target |
| --- | --- | --- |
| Active anchors (`open`/`in_progress` tickets + active decisions) | `drifted` = 0, `missing` = 0 | Assign re-anchor or regression fix |
| Unadopted/stale `assumption` on active tickets | 0 items > 48h | Adopt, refute, or retire in workbench |
| New `accepted` decisions without Git `file` anchors | 0 | Require pin before ticket closure |
| Unlogged retrospective decisions (outside P0 24h window) | 0 | Review process friction with Director |
| Pending proposal wait time (PM self-check) | Within agreed SLA | Clear queue or delegate non-L4 triage |
