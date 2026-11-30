# Moldloft Engineering Governance & Workflow Index

> **Context-Budget Rule**: Read **only** the single role file assigned to you below. Do not load other roles' procedures into your context. Load `anchors-and-gates.md` only when pinning/repairing Git anchors or resolving a `pre-push` failure.

Moldloft v2 is the **single source of truth** for product requirements, execution dependencies, explicit assumptions, technical decisions, and Git code evidence. Chat transcripts, verbal agreements, and code comments do not supersede Moldloft records.

## 1. RACI Role Router (Load Your File Only)

| Role | Read This File | Primary Responsibility |
| --- | --- | --- |
| **Owner / PM** | [docs/moldloft/owner-pm.md](moldloft/owner-pm.md) | Product intent, L4 boundaries, `assumption` adoption, proposal approval SLA, final ruling on `proposed` decisions, weekly hygiene |
| **Director (Direct Writer)** | [docs/moldloft/director.md](moldloft/director.md) | Ticket/DAG planning, autonomous project-aligned boundary re-scoping & scope expansion via `proposed` `decision` notes, diff & anchor review |
| **Implementer (Directed Writer)** | [docs/moldloft/implementer.md](moldloft/implementer.md) | Execute `ready` Director-planned tickets strictly within scope, Stop-and-Propose on ambiguity, pre-push self-check, hand-back receipt |
| **Proposer (Read-Only / Audit)** | [docs/moldloft/proposer.md](moldloft/proposer.md) | Read graph, run `verify_ground_truth`, submit structured MCP `propose_changes` batches, file `evidence`/`challenges` |
| **Shared Reference (On-Demand)** | [docs/moldloft/anchors-and-gates.md](moldloft/anchors-and-gates.md) | Exemptions, Git anchor pinning/status SOP, historical baseline SHA rule, `check-moldloft` & `pre-push` gate |

## 2. Four Lifecycle Gates (Shared Summary)

1. **Pre-Flight (DoR)** — Start only `ready` tickets; inspect neighbors, `review_notes`, and anchor drift before coding.
2. **In-Flight** — Directors declare project-aligned boundary re-scoping / scope expansion immediately via `decision` (`state: proposed`); Implementers stop and escalate on any ambiguity or scope conflict.
3. **Pre-Push & Review** — Pin landed decisions to committed code; pass the default `pre-push` read-only gate (`drifted`/`missing` = 0 in active scope; archive synced); cite `#<ticket_id>`.
4. **Closure (DoD)** — Mark `done` only after acceptance tests pass, anchors are `fresh`, assumptions are reviewed, and the tracked archive export is committed.

## 3. Project Profile: AGLIbot

- **CLI wrapper**: `ops/moldloft.ps1` (live DB: `workspace/moldloft/data/moldloft.db`, repo: `aglibot`, auto-mirror: `--mirror workspace/moldloft/archive`).
- **Archive snapshot**: `workspace/moldloft/archive/` — kept synchronized automatically on committed writes via `--mirror` (manual fallback: `ops/moldloft.ps1 export workspace/moldloft/archive`).
- **Read-only gate**: `ops/check-moldloft.ps1` (`-Scope active|all`, `-Target <id>`, `-Strict`).
- **Default Git hook**: `.githooks/pre-push` — enable with `git config core.hooksPath .githooks`.
- **Role bindings** (see root [AGENTS.md](../AGENTS.md)):
  - **Owner / PM**: Repository owner (sole L4 authority for `config/` & boundaries).
  - **Director**: Astra (`gpt-6.2-astra`, Codex) and Opus (owner's Claude Code).
  - **Implementer**: Sol (`gpt-6.2-sol`, Codex).
  - **Proposer**: AGLI's chat/judge models and all other models.
