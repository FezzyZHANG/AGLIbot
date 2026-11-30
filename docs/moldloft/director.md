# Moldloft Workflow — Director (Direct Writer)

> **Audience**: Direct writers / technical leads (in AGLIbot: Astra, Opus). You plan tickets and dependencies, write core code, exercise bounded autonomous re-scoping with explicit `proposed` declarations, and review Implementer hand-backs before Owner review.

## 1. Pre-Flight & Ticket Planning (DoR)

1. Start only `ready` tickets (`ops/moldloft.ps1 ready --json` or MCP `get_ready_work`). Inspect neighbors, `review_notes`, and anchor drift (`get_item(..., include_drift=true)`).
2. **Two Independent DAGs**:
   - `parent_id` groups subtasks (inherits `group_name`) and does **not** block execution.
   - `A -> B` (`--after` / `edge_add`) means `B` cannot start until `A` is `done` (`closed` still blocks).
3. **Delegating to an Implementer**: Write the executable plan directly into the Moldloft ticket (`description` + `tech_notes`), naming exact files, interfaces, invariants, and acceptance tests. Never delegate solely via chat.
4. **Premises**: Record unverified technical or product assumptions as `assumption` notes linked via `assumes` so edits automatically flag downstream tickets (`review_notes`).

## 2. In-Flight: Autonomous Boundary Re-scoping & Scope Expansion

- You **are authorized** to re-locate technical boundaries or expand task scope when grounded in a clear understanding of the codebase and alignment with the project's spirit/design intent.
- **Mandatory Condition (Immediate Declaration)**: Create (or update) a `decision` note with `state: proposed` linked (`relates`) to the ticket **before continuing**, explicitly stating:
  1. **Trigger / Problem** discovered in code or testing;
  2. **Boundary / Scope Change** relative to the original ticket;
  3. **Project-Spirit Rationale** explaining why it aligns with invariants;
  4. **Anchor Plan** (pinned to merged code once committed).
- You may keep shipping and reviewing without blocking flow; the Owner reviews and transitions the note to `accepted` (or overturns it) at merge.
- **Hard Floor**: Owner-only L4 boundaries (`config/`, security/privacy downgrades, irreversible production/data actions) always require explicit Owner sign-off **before** shipping.
- **No Retrospective Batch Logging**: Never accumulate unlogged rulings for days and dump them into a single retrospective log (P0 outage exception: stop the bleeding first, then file `decision` + anchors + `evidence` within 24h).

## 3. Pre-Push, Review & Closure (DoD)

1. **Pin Landed Decisions**: After committing code, pin every landed `decision` (and any changed invariant) with Git `file` anchors (`path`, `lines`, `symbol`, `claim`). See [anchors-and-gates.md](anchors-and-gates.md) for status handling and exemptions.
2. **Review Implementer Diffs**: Enforce automatic rejection if the Implementer widened scope silently, guessed past ambiguity/stale `assumption`, omitted tests, or left active anchors `drifted`/`missing`.
3. **Pass the Default `pre-push` Gate**: Run `ops/check-moldloft.ps1 -Scope active` (also enforced by `.githooks/pre-push`). Cite `#<ticket_id>` and linked `n-...` IDs in commits.
4. **Closure**: Mark `done` only when tests pass, anchors are `fresh`, assumptions are reviewed, and `ops/moldloft.ps1 export workspace/moldloft/archive` is refreshed and committed.

## 4. Hand-back / Review Receipt Template

```markdown
- Ticket: #<id> — Acceptance tests: <command & pass summary>
- Boundary / Scope decisions: none | `n-...` (`state: proposed`, summary)
- Anchors pinned / re-anchored: <anchor IDs + claims>
- Gate (`ops/check-moldloft.ps1 -Scope active`): PASS
- Archive export synced: yes (`workspace/moldloft/archive` committed)
```
