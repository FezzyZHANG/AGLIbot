---
id: n-agli-dec-moldloft-mirror
graph_id: default
version: 5
title: 'Moldloft auto-mirror (Scheme A): SQLite-authoritative incremental mirror with
  divergence guard and SSE status'
kind: decision
state: accepted
in_graph: true
summary: '采用方案 A 消除手动 moldloft export：保持 SQLite 为唯一写权威（严守无双写 2PC 契约），新增显式 --mirror/MOLDLOFT_MIRROR
  单向增量镜像、外部 git pull 分叉防覆盖保护，以及工作台 SSE 同步状态指示与一键重试。 Scheme A eliminates manual `moldloft
  export` while keeping SQLite as sole write authority (no dual-store 2PC): explicit
  `--mirror`/`MOLDLOFT_MIRROR` incremental one-way mirror, archive divergence guard
  against external `git pull` overwrites, and workbench SSE sync status with manual
  retry.'
created_at: '2026-11-30T17:27:12Z'
updated_at: '2026-12-01T02:26:36Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: note
  target_id: n-agli-dec-moldloft-governance
- relation: relates
  target_type: ticket
  target_id: 123
---
Trigger. Manual `moldloft export` after every CLI/workbench/MCP mutation created recurring archive
drift and workflow friction, yet turning Markdown/YAML into the write authority would break Moldloft's
single-SQLite ACID contract and invite cross-process Windows locking bugs.

Decision (2026-12-01, owner approved Scheme A direction; state=proposed pending final diff review):
1. Single SQLite authority preserved: SQLite remains the sole transactional store; the archive mirror
   is a managed one-way derived export configured explicitly via `--mirror DIR` or `MOLDLOFT_MIRROR`.
2. Incremental `_publish()`: compare existing UTF-8 bytes before staging/replacing so unchanged files
   are untouched, minimizing disk churn and Windows lock contention; `manifest.yaml` is still published last.
3. Divergence guard: before publishing, inspect existing `manifest.yaml` (if present). If any graph in
   the archive has a revision higher than live SQLite (or contains a graph absent from live SQLite, e.g.
   after an external `git pull` not yet imported), refuse to overwrite and surface `state: diverged`
   instead of silently clobbering upstream changes. Explicit `POST /api/mirror/sync` with `force: true`
   or manual `moldloft export` remains available as an intentional override.
4. Write-through modes: CLI/stdio-MCP commands mirror synchronously after each committed write; `serve`
   coalesces rapid UI saves on a single background worker thread (short debounce + shutdown flush) and
   streams `mirror` state over `/api/graphs/{id}/events` SSE for a masthead status indicator.
