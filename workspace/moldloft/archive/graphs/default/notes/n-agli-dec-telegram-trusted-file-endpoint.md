---
id: n-agli-dec-telegram-trusted-file-endpoint
graph_id: default
version: 4
title: Telegram file downloads trust only URLs derived from the configured bot base
kind: decision
state: proposed
in_graph: true
summary: 只有由配置的 Telegram bot base 推出的文件 URL 才走代理、免公网检查；带 url 的附件仍走公网检查。Only file URLs
  derived from the configured Telegram bot base skip the public-address check and
  use the proxy; attachments with a url still go through it.
created_at: '2026-11-30T16:19:45Z'
updated_at: '2026-11-30T16:20:23Z'
adopted_body_hash: null
links:
- relation: relates
  target_type: ticket
  target_id: 108
---
Problem (R14). getFile used the configured proxy, but the download went through urls::download with .no_proxy() and a local DNS check. Behind a proxy, or with poisoned DNS, Telegram images and documents failed. A #[cfg(test)] bypass in fetch_file hid this from the tests.

Decision (Opus, 2026-11-30, approved scope for Sol). Files are fetched with a dedicated client that shares the Telegram proxy and connect timeout, never follows redirects, rejects non-2xx, and caps size via read_capped. There is no local DNS pre-check for the trusted endpoint. The test Gemini added (telegram_file_resolution_uses_the_same_destination_check) asserted the opposite and was rewritten. attachments_share_size_and_destination_checks stays as the guard for attachments that carry a url.
