---
id: n-agli-ev-moldloft-v2-m01-m02
graph_id: default
version: 2
title: Moldloft v2 verification and fixes for M01 (#98) and M02 (#99)
kind: evidence
state: recorded
in_graph: true
summary: 2026-12-01 在 Moldloft v2 源码上实证复现并修复了 M01（#98，已决提案差异持久化）与 M02（#99，REST/HTML/MCP
  统一 Host 权威白名单），80/80 Python + 25/25 Node 测试全过并随 v2 合入 main（e6684a8，原 v1 保留在 v1-deprecated
  4903d28）。 Verified and fixed M01 (#98 durable proposal diffs) and M02 (#99 unified
  HTTP Host authority) on Moldloft v2 (commits a2e1cd1, d668784; merged to main e6684a8
  with v1 preserved at v1-deprecated 4903d28). 80/80 Python + 25/25 Node tests passed.
created_at: '2026-12-01T03:10:08Z'
updated_at: '2026-12-01T03:10:09Z'
adopted_body_hash: null
links:
- relation: supports
  target_type: ticket
  target_id: 98
- relation: supports
  target_type: ticket
  target_id: 99
---
Verification on Moldloft v2 (2026-12-01):
- M01 (#98): `store.py::inspect_proposal` previously re-ran `_preview` against the already-mutated
  graph for decided proposals, producing empty diffs for updates/creates/deletes and reversed diffs
  for reviewer-amended proposals. Fixed in Moldloft `a2e1cd1`: `submit_proposal` stores `proposed_changes`,
  `apply_proposal` stores real-ID `changes` in `result_json`, `inspect_proposal` serves durable stored
  diffs for decided proposals, `markdown_io.py` validates `proposed_changes` on import, and `review.js`
  renders both proposed and applied diffs when amended. Covered by
  `tests/test_proposals.py::test_m01_preserves_proposed_and_approved_diffs_across_lifecycle_and_restart`.
- M02 (#99): `app.py` security middleware previously checked `Origin` against the request's own
  unvalidated `Host`, allowing arbitrary Host + matching Origin on REST/HTML while MCP enforced its
  own allowlist. Fixed in Moldloft `d668784`: `config.py::resolve_allowed_hosts` and `host_allowed`
  enforce one shared allowlist (loopback + `MOLDLOFT_ALLOWED_HOSTS` / `MOLDLOFT_MCP_ALLOWED_HOSTS` +
  explicit non-wildcard `--host`) across REST, HTML, static, and MCP routes (HTTP 421 on unapproved
  Host; HTTP 403 preserved for cross-origin and Sec-Fetch-Site writes). Covered by
  `tests/test_api_mcp.py::test_m02_http_authority_validated_across_rest_html_and_mcp`.
- Test suite: `unittest` 80/80 OK, `node --test` 25/25 PASS, `git diff --check` clean.
- Branches pushed to `origin`: `v1-deprecated` (`4903d28`), `refactor/v2-clean` (`d668784`), `main` (`e6684a8`).
