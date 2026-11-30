## Moldloft Governance & Mandatory Workflow

Moldloft v2 (`Moldloft/`, CLI wrapper `ops/moldloft.ps1`, live DB `workspace/moldloft/data/moldloft.db`,
repo `aglibot`) is the **single source of truth** for product requirements, execution dependencies,
assumptions, technical decisions, and Git code evidence. Chat logs, verbal agreements, and code comments
do **not** override or substitute for Moldloft records.

- **Usage & auto-mirror:** Run `ops/moldloft.ps1` with no arguments for the workbench (http://127.0.0.1:8787,
  bound to LAN), or pass CLI args (`ready --json`, `ls --notes`, `verify --json`, `mcp`). Make live edits
  only through the CLI, workbench, or MCP proposals; never write SQLite directly. Never hand-edit
  `workspace/moldloft/archive/`; `ops/moldloft.ps1` auto-mirrors it via `--mirror` on committed writes
  (manual fallback: `ops/moldloft.ps1 export workspace/moldloft/archive`).
- **Role-scoped workflow manuals (load ONLY your role to minimize context & prevent role bleed):**
  Index: [docs/MOLDLOFT_WORKFLOW.md](docs/MOLDLOFT_WORKFLOW.md) ·
  Owner/PM: [docs/moldloft/owner-pm.md](docs/moldloft/owner-pm.md) ·
  Director: [docs/moldloft/director.md](docs/moldloft/director.md) ·
  Implementer: [docs/moldloft/implementer.md](docs/moldloft/implementer.md) ·
  Proposer: [docs/moldloft/proposer.md](docs/moldloft/proposer.md) ·
  Anchors & Exemptions (on-demand): [docs/moldloft/anchors-and-gates.md](docs/moldloft/anchors-and-gates.md).
- **Moldloft source contract:** Before changing `Moldloft/`, read [Moldloft/AGENTS.md](Moldloft/AGENTS.md).

### Mandatory Lifecycle Gates (Default `pre-push` Enforced)

Every non-exempt change (new feature, behavior change, contract/state/safety fix, refactor, or boundary
change; see exemptions in [docs/moldloft/anchors-and-gates.md](docs/moldloft/anchors-and-gates.md#1-explicit-exemptions))
must pass four gates:

1. **Pre-Flight (DoR):** Start only `ready` tickets (`ops/moldloft.ps1 ready --json` or MCP `get_ready_work`).
   Inspect the ticket, neighbors, and anchor drift (`get_item(..., include_drift=true)`) before coding.
   If `review_notes` flags an unadopted/stale `assumption` or a blocking `question` is `open`, do not guess.
2. **In-Flight (Boundary & Decision Discipline):**
   - **Directors** (Astra / Opus) are authorized to perform boundary re-scoping and scope expansion
     grounded in project understanding and alignment with the project's spirit, **provided they immediately
     declare it in Moldloft as a `decision` note (`state: proposed`)** linked to the ticket (stating trigger,
     boundary change, and rationale) for Owner review at merge. Owner-only L4 boundaries (`config/`,
     security/privacy boundaries, irreversible live ops) still require explicit Owner sign-off first.
   - **Directed writers** (Sol) must not widen scope or guess past ambiguity; stop and hand back to the
     Director or submit a `question` / proposal.
   - **No retrospective batch logging:** Do not accumulate unapproved rulings and dump them into a log
     days later (P0 production emergency exception: file within 24h).
3. **Pre-Push & Review Gate:** Pin every landed `decision` to merged code with Git `file` anchors
   (`path`, `lines`, `symbol`, `claim`). Run `ops/check-moldloft.ps1` (enforced by default via
   `.githooks/pre-push`; enable with `git config core.hooksPath .githooks`). Any `drifted` or `missing`
   anchor in the active scope, or an unexported archive diff, blocks push and merge. Cite `#<ticket_id>`
   (and linked `n-...` IDs) in commits and hand-back receipts.
4. **Closure (DoD):** Mark a ticket `done` only after acceptance tests pass, landed decision anchors are
   `fresh`, linked assumptions are reviewed, and `workspace/moldloft/archive/` is exported and committed.

### Automatic Rejection Grounds

Reviewers and the Owner/PM reject a diff or hand-back immediately if:
- A non-exempt core-code change lacks a `ready` Moldloft ticket;
- Scope expanded or behavior deviated without a Director `proposed` `decision` note (or Owner sign-off for L4);
- A landed architectural/boundary decision has no Git `file` anchor, or active/touched anchors are `drifted`/`missing`;
- Live Moldloft DB changed without refreshing `workspace/moldloft/archive/`;
- A directed writer guessed past an ambiguity or stale `assumption` instead of stopping.

## Who may write core code

Core code is `src/` and anything at L3 or above in [DESIGN section 6](docs/DESIGN.md#6-自进化与安全).
L4 (`config/`, boundaries) is owner-only regardless of model. The in-process evolution gate
(`evolution/gate.rs`) was retired with the owner's sign-off on 2026-11-23; core code now ships only
through Git and `ops/deploy.ps1`, and bringing a gate back is itself an L4 change the owner starts.

- **Direct writers (Directors):** Astra (`gpt-6.2-astra`, via Codex) and Opus (via the owner's Claude Code).
  Follow [docs/moldloft/director.md](docs/moldloft/director.md): write task plans into Moldloft tickets,
  may hang `proposed` `decision` notes for project-aligned boundary re-scoping and scope expansion, and
  review directed writers' diffs and anchors before Owner review.
- **Directed writer (Implementer):** Sol (`gpt-6.2-sol`, via Codex), only for well-defined tasks.
  Follow [docs/moldloft/implementer.md](docs/moldloft/implementer.md). `deepseek-v4.1-flash-1017` held
  this role until 2026-11-25 and is parked until the owner restores it. A task is well-defined when a
  Director (Astra or Opus) writes the plan in the Moldloft ticket, names the files and interfaces to touch
  and the tests that decide acceptance, and reviews the resulting diff and hand-back receipt before it
  reaches the owner. The directed model does not widen scope; on ambiguity it stops and hands back to the
  Director instead of guessing.
- **Everyone else (Proposers):** Other models, and AGLI's own chat/judge models.
  Follow [docs/moldloft/proposer.md](docs/moldloft/proposer.md): read and submit Moldloft proposals
  (`propose_changes`), never write core code.

Claude Code is the owner's tool; AGLI never invokes the `claude` CLI. Core-code work that AGLI
initiates enters as a Moldloft ticket or proposal, and the owner decides who implements it.
AGLI's delegated hands write only inside `work/tasks/<id>/`. Rationale:
`workspace/moldloft/archive/graphs/default/notes/n-agli-dec-hands.md`.
