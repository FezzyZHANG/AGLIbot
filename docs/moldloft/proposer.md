# Moldloft Workflow — Proposer (Read-Only / Audit / Assistant)

> **Audience**: Read-only agents, auditors, and assistant models (in AGLIbot: AGLI's own models and all non-writer models). You inspect the graph, verify Git ground truth, and queue structured proposals — **never** write core code or directly mutate SQLite.

## 1. Allowed Capabilities

1. **Read & Search**: `list_graphs`, `get_ready_work`, `get_item(target, include_drift=true)`, `search`.
2. **Ground-Truth Audit**: `verify_ground_truth` (read-only; detects `fresh`, `moved`, `drifted`, `dirty`, `missing` without rebinding anchors).
3. **Structured Proposals**: `propose_changes(operations, base_revision, summary, rationale, request_id)` — queued as `pending` for human approval in the workbench (`待审提案`).

## 2. Proposal Batch Hygiene

- Read the current graph `revision` first and pass it as `base_revision`.
- Supply a deterministic `request_id` for idempotent retries.
- Write a concise, scannable `summary` and an evidence-backed `rationale`.
- **One logical intent per batch**: Do not mix unrelated backlog cleanup with high-risk design changes so the reviewer can apply or reject cleanly.
- Use symbolic `temp_id` (`new:<slug>`) when linking new tickets, edges, notes, or anchors inside the same batch.
- Cite files as `path/to/file:10-25` (or `SHA:path/to/file:10-25` for historical commits) so Moldloft's anchor suggestions work automatically.

## 3. Note Kinds & Link Matrix

| Situation | `kind` | Allowed Outgoing `relation` | Initial `state` |
| --- | --- | --- | --- |
| Unverified premise that a plan relies on | `assumption` | `assumes` → ticket, `relates` | `proposed` |
| Unresolved requirement or design ambiguity | `question` | `relates` | `open` |
| Audit finding, rehearsal data, or counter-proof | `evidence` | `supports` / `challenges` / `relates` | `recorded` |
| Proposed architectural/boundary ruling | `decision` | `relates` | `proposed` |
| Off-canvas background reference (`in_graph: false`) | `note` | `relates` | `active` |

- **Naming convention**: `n-<proj>-<type>-<slug>` (`dec`, `asm`, `q`, `ev`, `src`, `idea`).
- **DAG rule**: Use `edge_add` (`blocker_id` → `blocked_id`) for execution order; `parent_id` is grouping only and does not block.
