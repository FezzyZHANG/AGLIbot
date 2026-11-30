---
id: n-agli-asm-social-drive-not-priority
graph_id: default
version: 2
title: A social drive may not be the priority
kind: assumption
state: proposed
in_graph: true
summary: '主人 2026-12-01：恢复社交驱力可能不是当前的优先项。Owner 2026-12-01: restoring a social drive
  may not be the priority right now.'
created_at: '2026-11-30T16:07:23Z'
updated_at: '2026-11-30T16:08:08Z'
adopted_body_hash: null
links:
- relation: assumes
  target_type: ticket
  target_id: 120
- relation: relates
  target_type: ticket
  target_id: 119
---
Context. Gemini's refactor phase 3 (31dab7b, 'slim state/context/decide') removed drives, mood and energy from src/mind/state.rs (about 350 lines). The 2026-11-23 feature triage did not list this removal: R12 covers other deletions.

Live behaviour since 50b344c: the heartbeat ticks every 300 s (heartbeat.tick_s). decide runs only at a model-chosen revisit time, after the fixed 3 h proactive gap (heartbeat.proactive_gap_hours), or on events such as a finished task or a new inbox task. 590a346 also woke decide when a drive (social, curiosity) ran high, and /status showed energy and drives. DESIGN section 3 (drives) and section 5 (energy and rhythm) describe the intended behaviour.

The owner holds this as an assumption, not a decision. #120 holds the minimal restore and is blocked by the owner's decision in #119.
