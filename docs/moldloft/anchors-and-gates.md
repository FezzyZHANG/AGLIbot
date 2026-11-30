# Moldloft Reference — Exemptions, Git Anchors & Pre-Push Gate

> **When to Load**: Load this reference only when deciding whether a change is exempt, pinning/repairing Git anchors, or resolving a `pre-push` gate failure.

## 1. Explicit Exemptions (Preventing Bureaucracy)

You do **not** need a new `decision` note or new Git anchors for:
- Typo fixes, wording polish, or pure formatting changes;
- Purely local refactors inside a function/module that preserve external contracts, invariants, state transitions, and anchored claims (still re-anchor if an existing pin becomes `moved`);
- Adding unit tests that cover an already-anchored contract without changing behavior.

## 2. What Must Be Anchored (and Anti-Patterns)

Pin Git `file` anchors (`path`, `start_line`–`end_line`, `symbol`, `claim`) for high-drift-cost code:
1. Security, ACL, privacy, and trust-boundary enforcement;
2. State-machine invariants and terminal-state guards;
3. Persistence schemas, migrations, and deploy/rollback guards;
4. External protocol, proxy, and allowlist boundaries;
5. The concrete implementation of every `accepted` or landed `proposed` `decision` note.

> **Anti-Pattern — Never Fan Out Global Policy Pins**: Do not pin the same repository-wide policy paragraph (such as `AGENTS.md`) onto dozens of individual feature tickets. Pin it once on its governing `decision` note (e.g., `n-agli-dec-hands`).

## 3. Handling the Five Verification Statuses

| Status | Meaning | Required Action |
| --- | --- | --- |
| `fresh` | Committed span matches pin at `HEAD`; tracked scope is clean | Pass. |
| `moved` | Exact span exists at new line numbers in the same path | Verify claim still holds, then `ops/moldloft.ps1 anchor reanchor <id> --ref HEAD --lines START-END`. |
| `drifted` | Pinned span changed or branch/commit diverged | **Blocks push/merge.** Fix code regression, or update/supersede the decision/claim and re-anchor explicitly. |
| `missing` | Target file, ref, or span no longer exists | **Blocks push/merge.** Re-anchor to relocated code, or remove obsolete pin and mark old decision `superseded`. |
| `dirty` | Committed check passes, but uncommitted edits exist in scope | Commit or stash local edits and re-verify before pushing. |

### Live Invariant Pins vs. Historical Baseline Pins
- **Live invariant pins** track `HEAD` and must remain `fresh`.
- **Historical baseline pins** deliberately cite an earlier commit (e.g., deleted code from `590a346` referenced by a restore ticket, or pre-fix bug evidence on a `done` ticket). Include the pinned commit's short SHA (7+ hex chars) explicitly in `claim` (e.g., `在 590a346，...`). The gate verifies `pinned_sha` matches that commit and is an ancestor of `HEAD`, classifying it as informational `historical` instead of a live drift failure.

## 4. Default `pre-push` Gate & Commands

- **Enable per clone**: `git config core.hooksPath .githooks` (hook file: `.githooks/pre-push`).
- **Default check (`pre-push`)**: `powershell -NoProfile -ExecutionPolicy Bypass -File ops/check-moldloft.ps1 -Scope active`
  - Blocks push (`exit 2`) if any active (`open`/`in_progress` ticket or active note) non-historical anchor is `drifted`/`missing`, or if live SQLite `revision` differs from `workspace/moldloft/archive/manifest.yaml`.
  - Warns on `moved`/`dirty` anchors and unadopted/stale `assumption` links (`-Strict` turns warnings into blockers).
- **Weekly full-graph audit**: `ops/check-moldloft.ps1 -Scope all`
- **Single-item check**: `ops/check-moldloft.ps1 -Target "#118" -Strict`
- **Archive sync**: `ops/moldloft.ps1` auto-mirrors `workspace/moldloft/archive/` via `--mirror` after committed writes (manual fallback: `ops/moldloft.ps1 export workspace/moldloft/archive`; if external `git pull` causes `diverged`, import or force-sync explicitly).
- **P0 emergency escape hatch**: `MOLDLOFT_SKIP_PRE_PUSH=1 git push` (strictly P0 outages only; must backfill Moldloft + anchors within 24h).
