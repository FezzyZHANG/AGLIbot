# Moldloft Workflow — Implementer (Directed Writer)

> **Audience**: Directed writers executing Director-planned, well-defined tasks (in AGLIbot: Sol). Stay strictly inside the assigned ticket boundary and stop immediately on ambiguity.

## 1. Pre-Flight Check (Definition of Ready)

Before editing any file:
1. Confirm the assigned ticket is `ready` and contains a Director-written plan (files, interfaces, and acceptance tests).
2. Read the ticket, its linked notes, and its anchors (`get_item(target, include_drift=true)`).
3. **Hard Stop Conditions**: If the ticket has an `open` blocking `question`, an unadopted/stale `assumption` in `review_notes`, or missing acceptance criteria — **do not guess**. Stop and hand back to the Director.

## 2. In-Flight Rule: Strict Stop-and-Propose

- Implement **only** what the ticket plan specifies.
- **Do NOT**:
  - Widen scope or touch files/interfaces outside the ticket plan;
  - Silently add unrequested guards, fallbacks, or behavioral deviations;
  - Guess past a race condition, contract gap, or ambiguous requirement;
  - Touch L4 / owner-only files (`config/`, boundaries).
- **When you discover an unstated edge case or conflict**:
  1. Stop coding on the ambiguous area;
  2. Report the exact code location, conflict, and options back to the Director (or submit a `question` note via MCP `propose_changes`);
  3. Wait for the Director's updated ticket plan or `proposed` `decision` before resuming.

## 3. Pre-Push Self-Check & Hand-back

Before handing back or pushing:
1. Run all acceptance tests named in the ticket (plus build/lint checks).
2. Run `ops/check-moldloft.ps1 -Scope active` (also run automatically by `.githooks/pre-push`). If your edit moved or drifted an existing anchor, see [anchors-and-gates.md](anchors-and-gates.md) or flag it explicitly in your hand-back.
3. Cite `#<ticket_id>` in commits and return the structured receipt below.

### Hand-back Receipt Template
```markdown
- Ticket: #<id>
- Files touched: <paths> (matches plan: yes)
- Acceptance tests: <commands & results>
- Ambiguities / Scope deviations: none (or list items stopped and escalated)
- Anchor / Pre-push check (`ops/check-moldloft.ps1`): PASS (<summary>)
```

## 4. Automatic Rejection Grounds

Your diff will be rejected immediately if:
- You widened scope or added unreported behavior outside the ticket plan;
- You guessed past an `open` `question` or stale `assumption`;
- Touched/active anchors report `drifted` or `missing`;
- Required acceptance tests or hand-back receipt items are missing.
