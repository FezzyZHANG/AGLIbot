# Moldloft Engineering Governance & Workflow Standard

> **Scope**: Reusable team workflow standard for projects that use **Moldloft v2** to align product requirements, technical decisions, assumptions, and Git code truth across human engineers, project managers, and AI coding agents.
>
> For this repository's concrete bindings (commands, roles, L4 boundaries), see [Project Profile: AGLIbot](#9-project-profile-aglibot) and root [AGENTS.md](../AGENTS.md).

---

## 1. Core Principle: One Source of Truth, Four Transition Gates

Moldloft exists to prevent the silent divergence of **product intent**, **technical decisions**, and **merged code**. To keep bureaucracy low while eliminating silent drift:

1. **Authority**: Requirements, dependency order, explicit assumptions, technical decisions, and code-to-design evidence live in Moldloft. Chat transcripts, verbal agreements, and inline code comments do **not** supersede Moldloft records.
2. **Gate Transitions, Not Every Keystroke**: Developers are not asked to log routine coding steps. Discipline is enforced at **four lifecycle transitions**:
   - **Pre-Flight (Definition of Ready)** — before writing code;
   - **In-Flight (Boundary & Decision Discipline)** — when reality diverges from the plan;
   - **Pre-Push / Pre-Merge (Ground-Truth Gate)** — before code leaves the local branch or enters review;
   - **Closure (Definition of Done)** — before marking a ticket `done`.
3. **Tool-Enforced Objectivity**: Compliance is checked by Moldloft's native signals (`ready`, `review_notes`, `propose_changes`, `verify`, and archive export sync) and enforced by default via a Git `pre-push` gate — not by ad-hoc nagging.

```mermaid
flowchart LR
    A["1. Pre-Flight DoR"] -->|"ready ticket + no blocking review_notes"| B["2. Implementation"]
    B -->|"Implementer hits ambiguity/scope"| C["Stop-and-Propose: question or proposal"]
    B -->|"Director re-scopes within project spirit"| D["Declare proposed decision note"]
    C -->|"Director/Owner resolves"| B
    D -->|"Proceed; Owner reviews at merge"| E["3. Pre-Push / Review Gate"]
    B -->|"Within existing spec"| E
    E -->|"Pin/reanchor + verify clean + archive synced"| F["4. Closure DoD"]
    E -.->|"drifted/missing or unrecorded decision"| R["Automatic Rejection"]
    R -.-> B
```

---

## 2. Roles & Accountability (RACI)

| Role | Responsibilities | Write / Approval Authority |
| --- | --- | --- |
| **Owner / PM** | Defines product intent, priorities, and acceptance criteria; resolves blocking `question` notes; adopts/re-adopts `assumption` notes; accepts or overturns `proposed` `decision` notes; enforces L4 / owner-only boundaries. | Approves/rejects MCP proposals (`apply`/`reject`); owns final ruling on `accepted` decisions and `adopted` assumptions. **SLA commitment**: blocking `question`/proposal items should be ruled promptly so implementers are not left idle (if delayed, developers switch to the next `ready` ticket rather than guessing). |
| **Director (Direct Writer)** | Breaks down work into tickets and explicit dependency edges (`A -> B`); authors executable plans and acceptance tests on tickets; **may perform boundary re-scoping or scope expansion grounded in project understanding and alignment with the project's spirit**, provided it is explicitly declared as a `proposed` `decision` note; reviews Implementer diffs and anchors before Owner review. | Direct code writes (excluding owner-only L4 boundaries); may create/update tickets and hang `proposed` `decision` notes without blocking flow, subject to Owner review at merge. |
| **Implementer (Directed Writer)** | Picks up `ready` tickets with a Director-written plan; implements strictly within stated scope; writes verification tests; runs pre-push checks; hands back with a structured receipt. | Writes code only within assigned ticket scope. **Never silently widens scope or guesses past ambiguity** — must stop and escalate via `question` / `propose_changes` / hand-back to Director. |
| **Proposer (Read-Only / Audit / Assistant Agents)** | Reads graphs, runs read-only `verify` audits, surfaces defects or counter-evidence (`evidence` with `challenges`/`supports`), and queues structured batches via MCP `propose_changes`. | Read-only on core code; graph edits go exclusively through MCP `propose_changes` and human approval. |

---

## 3. Lifecycle Gates & Operating Rules

### 3.1 Gate 1 — Pre-Flight (Definition of Ready)
Before writing non-trivial code:
1. Confirm the ticket is `ready` (`ready --json` or MCP `get_ready_work`). Only `open` tickets whose direct blockers are all `done` qualify (note: a `closed` blocker still blocks until removed or resolved).
2. Read the ticket, its neighbors, and its anchors (`get_item(target, include_drift=true)`).
3. Check `review_notes` (unadopted or modified `assumption` premises) and `open` `question` links:
   - **Implementer**: if any blocking `question` is `open` or an `assumption` is unadopted/stale, **stop and escalate**.
   - **Director**: either resolve/clarify with Owner first, or explicitly state the working premise as a `proposed` `assumption`/`decision` if safe and reversible within project spirit.

### 3.2 Gate 2 — In-Flight (Boundary Re-scoping & Decision Discipline)
Reality often reveals edge cases mid-implementation. Handle them by role:

- **Director (Allowed Autonomous Re-scoping with Explicit Declaration)**:
  - A Director **is authorized** to re-locate technical boundaries or expand task scope when grounded in a clear understanding of the codebase and the project's spirit/design intent.
  - **Mandatory condition**: the Director must declare the call **immediately** by creating (or updating) a `decision` note in `state: proposed` linked to the ticket (`relates`). The note must state:
    1. **Problem / Trigger** (what was discovered in code or testing);
    2. **Boundary / Scope Change** (what changed relative to the original ticket);
    3. **Alignment Rationale** (why this aligns with project spirit/invariants);
    4. **Anchor plan** (pinned to merged code once committed).
  - The Director may proceed with implementation and review without stalling, while the Owner/PM reviews and transitions the note to `accepted` (or overturns/revises it) cleanly at merge/review time.
  - **Hard floor**: Owner-only boundaries (e.g., L4 configuration, security/privacy downgrades, irreversible production/data changes) always require explicit Owner sign-off before shipping.
- **Implementer (Strict Stop-and-Propose)**:
  - Must not silently add unrequested guards, rewrite contracts, or broaden file touch lists.
  - On discovering an unstated race, contract gap, or scope conflict, stop and either hand back to the Director or submit a `question` / `propose_changes` batch.
- **No Retrospective Batch Confessions**:
  - Do not accumulate undocumented technical or PM rulings for days and dump them into a single retrospective log after deployment.
  - **P0 Emergency Exception**: during an active production outage, stop the bleeding first; within **24 hours**, file the `decision` note, pin its Git anchors, and attach an `evidence` note summarizing the incident.

### 3.3 Gate 3 — Pre-Push & Code Review (Ground-Truth Gate)
Default enforcement runs automatically on **`git push`** via the repository `pre-push` hook (backed by the read-only verification script). Before pushing or requesting review:

1. **Pin Decisions to Code**: Every `decision` note landed by the change must have Git `file` anchors (`path`, `start_line`–`end_line`, `symbol`, `claim`) pinned to the committed lines.
2. **Verify Ground Truth**: Run the Moldloft check script (or let `pre-push` run it).
   - Any **`drifted`** or **`missing`** anchor on the touched ticket, its linked notes, active (`open`/`in_progress`) tickets, or `accepted`/`proposed` decisions **blocks push and merge**.
   - Any **`moved`** anchor must be reviewed for semantic equivalence and explicitly re-anchored (`anchor reanchor <id> --ref HEAD --lines ...`). Never blindly re-anchor without checking the `claim`.
3. **Traceable Commits**: Commit messages and hand-back receipts must cite `#<ticket_id>` (and linked `n-...` note IDs when applicable).
4. **Sync Tracked Archive**: Whenever live Moldloft state changes, run the export command so the tracked archive snapshot matches the live SQLite graph revision before pushing.

### 3.4 Gate 4 — Closure (Definition of Done)
A ticket may move to `done` only when **all** of the following hold:
- Required build, tests, and acceptance checks pass;
- Every landed technical decision has a `decision` note linked to the ticket with `fresh` Git anchors;
- Linked `assumption` premises have been reviewed/adopted (or explicitly retired/refuted);
- No unresolved `drifted`/`missing` anchors remain on the ticket or its linked notes;
- The exported archive directory is up to date and committed.

---

## 4. Graph Modeling Rules & Exemptions

### 4.1 Containment vs. Dependency (Two Independent DAGs)
- **`parent_id` (Containment)**: Groups subtasks under an epic/parent; children inherit the root's `group_name`. **It does NOT block execution.**
- **`A -> B` (`ticket_edges`)**: Means `B` cannot start until `A` is `done`. Whenever order matters, add an explicit dependency edge (`--after` / `edge_add`).

### 4.2 Note Kinds & Link Decision Matrix

| Situation | Note `kind` | Required Link (`relation`) | Lifecycle States |
| --- | --- | --- | --- |
| Product or engineering plan depends on an unverified premise or external constraint | `assumption` | `assumes` → ticket(s) | `proposed` → `adopted` (re-adopt after edits) / `refuted` / `retired` |
| Ambiguous requirement, competing designs, or unresolved blocker | `question` | `relates` → ticket(s) | `open` → `resolved` (link resulting `decision`) |
| Technical ruling, boundary re-scoping, scope expansion, or architectural trade-off | `decision` | `relates` → ticket(s) | `proposed` → `accepted` → `superseded` |
| Audit report, benchmark, rehearsal data, reproduction, or counter-proof | `evidence` | `supports` or `challenges` → note/ticket | `recorded` → `superseded` |
| Background reading or reference material that should not clutter the canvas | `note` (`in_graph: false`) | `relates` (optional) | `active` → `archived` |

- **Naming convention**: `n-<proj>-<type>-<slug>`, where `<type>` is `dec` (decision), `asm` (assumption), `q` (question), `ev` (evidence), `src` (source), or `idea`.
- **Cite paths for auto-suggestions**: Write `path/to/file:10-25` (or `SHA:path/to/file:10-25` for historical commits) in `tech_notes` and note bodies so `anchor suggest` can detect them automatically.

### 4.3 Explicit Exemptions (Preventing Bureaucracy)
You do **not** need to create a `decision` note or new Git anchors for:
- Typo fixes, wording polish, or pure formatting changes;
- Purely local refactors inside a function/module that preserve external contracts, invariants, state transitions, and anchored claims (re-anchor if an existing pin becomes `moved`);
- Adding unit tests that further cover an already-anchored contract without changing behavior.

---

## 5. Git Ground-Truth Anchor Governance

### 5.1 What Must Be Anchored
Pin Git `file` anchors for code that carries **high drift cost**:
1. Security, ACL, privacy, and trust-boundary enforcement;
2. State-machine invariants and terminal-state guards;
3. Persistence schemas, migration logic, and deploy/rollback guards;
4. External protocol, proxy, and allowlist boundaries;
5. The concrete implementation of every `accepted` (and landed `proposed`) `decision` note.

### 5.2 Handling the Five Verification Statuses

| Status | Meaning | Required Action |
| --- | --- | --- |
| `fresh` | Committed span matches pin at `HEAD` and tracked scope is clean | Pass. |
| `moved` | Exact span exists at new line numbers in the same path | Verify context/claim still holds, then `anchor reanchor <id> --ref HEAD --lines START-END`. |
| `drifted` | Pinned span changed, or branch/commit diverged | **Blocks push/merge.** Either fix the regression in code, or update/supersede the decision/ticket claim and re-anchor explicitly. |
| `missing` | Target file, ref, or span no longer exists | **Blocks push/merge.** Re-anchor to the relocated implementation, mark historical reference explicitly, or remove the obsolete pin and mark old decision `superseded`. |
| `dirty` | Committed check passes, but uncommitted edits exist in scope | Commit/stash local edits and re-verify before push. |

> **Historical Baseline Pins vs. Live Invariant Pins**:
> - **Live invariant pins** track `HEAD` (e.g., an active ticket's target code or an `accepted`/`proposed` `decision` note). They must stay `fresh`; `drifted`/`missing` blocks `pre-push`.
> - **Historical baseline pins** intentionally cite a pre-refactor or historical commit (e.g., deleted code from `590a346` that a restore ticket references). To distinguish them cleanly without disabling drift checks, explicitly include the pinned commit's short SHA (7+ hex chars) in the anchor `claim` (e.g., `在 590a346，...`). The gate script verifies that `pinned_sha` matches the cited commit and is an ancestor of `HEAD`, treating it as an informational historical snapshot rather than a live drift error.
> - **Anti-pattern — do not fan out global policy pins**: Never pin the same repository-wide policy paragraph (such as `AGENTS.md`) onto dozens of individual feature tickets; pin it once on the governing `decision` note so policy updates do not cause mass false-positive drift.

---

## 6. MCP Proposals & Automatic Rejection Grounds

### 6.1 MCP Proposal Rules
- Agents operating over MCP submit graph changes via `propose_changes` with the current `base_revision`, a deterministic `request_id`, a concise `summary`, and an auditable `rationale`.
- Keep one logical intent per proposal batch (do not bundle unrelated backlog cleanup with high-risk architectural decisions).

### 6.2 Automatic Rejection Grounds (Code Review & Handoff)
A diff, PR, or hand-back is **rejected immediately** (without debating style) if any of the following apply:
1. Non-exempt core-code change has no corresponding `ready` Moldloft ticket;
2. Unreported scope expansion or behavioral deviation (Director failed to hang a `proposed` `decision` note, or Implementer widened scope without escalating);
3. Landed architectural/boundary decision has no Git `file` anchor, or touched/active anchors report `drifted` or `missing`;
4. Live Moldloft database was modified without refreshing the tracked archive export;
5. Implementer guessed past a blocking `question` or unadopted/stale `assumption` instead of stopping.

---

## 7. Standard Templates

### 7.1 Pre-Flight Brief (Before Coding)
```markdown
- Ticket: #<id> (graph revision: <rev>, status: ready)
- Blocking questions / stale assumptions (`review_notes`): none | <list>
- Existing anchors checked (`include_drift=true`): <all fresh | list>
- Planned files & acceptance tests: <paths / test names>
```

### 7.2 Hand-back / Review Receipt (Before Push / Merge)
```markdown
- Ticket: #<id> — Acceptance criteria verified: <tests run & result>
- Scope / Boundary changes: none | Director `proposed` decision `n-...` (rationale summarized)
- Anchors pinned / re-anchored: <anchor IDs + claims>
- Pre-push check (`check-moldloft`): PASS (<summary>)
- Archive export synced: yes (`export` committed)
```

---

## 8. Health Metrics & Weekly Hygiene (PM Cadence)

Run a 10-minute weekly hygiene check on the full graph (`-Scope all`):

| Metric | Target | Signal |
| --- | --- | --- |
| Active anchor freshness (`open`/`in_progress` tickets + `accepted`/`proposed` decisions) | `drifted` = 0, `missing` = 0 | Code-to-design alignment |
| Unadopted/stale `assumption` dwell time | 0 items > 48h on active tickets | Premise alignment speed |
| Unanchored `accepted` decisions | 0 new unanchored decisions | Ground-truth coverage |
| Retrospective (post-deploy) unlogged decisions | 0 outside P0 emergency 24h window | Process adherence |
| Proposal review wait time (PM self-check) | Within agreed SLA | Prevents queue bottlenecks |

---

## 9. Project Profile: AGLIbot

Concrete bindings for this repository:

- **Moldloft CLI wrapper**: `ops/moldloft.ps1` (DB: `workspace/moldloft/data/moldloft.db`, repo name: `aglibot`).
- **Archive snapshot**: `workspace/moldloft/archive/` — refresh with `ops/moldloft.ps1 export workspace/moldloft/archive`.
- **Read-only gate script**: `ops/check-moldloft.ps1` (supports `-Scope active|all`, `-Target <id>`, `-Strict`).
- **Default Git hook**: `.githooks/pre-push` — enabled via `git config core.hooksPath .githooks`. Runs `ops/check-moldloft.ps1 -Scope active` before every `git push` so both humans and coding agents get immediate, actionable feedback.
- **Role mapping** (per root [AGENTS.md](../AGENTS.md)):
  - **Owner / PM**: Repository owner (sole authority on L4 `config/` & boundaries, final acceptance of `proposed` decisions and releases).
  - **Director (Direct Writers)**: Astra (`gpt-6.2-astra`, via Codex) and Opus (via owner's Claude Code). Authorized to hang `proposed` `decision` notes for project-aligned boundary re-scoping and scope expansion.
  - **Implementer (Directed Writer)**: Sol (`gpt-6.2-sol`, via Codex) for Director-planned, well-defined tasks.
  - **Proposer**: AGLI's own models and all other models (read + MCP proposals only).
