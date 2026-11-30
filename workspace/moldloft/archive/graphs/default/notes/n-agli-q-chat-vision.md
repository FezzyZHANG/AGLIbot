---
id: n-agli-q-chat-vision
graph_id: default
version: 2
title: 'Should chat receive images directly (scenarios chat vision: true)?'
kind: question
state: open
in_graph: true
summary: 'chat 场景要不要开 vision: true，让聊天模型直接看图？主人 2026-12-01 尚未决定。Should the chat scenario
  get vision: true so the chat model sees images directly? Owner undecided as of 2026-12-01.'
created_at: '2026-11-30T16:07:24Z'
updated_at: '2026-11-30T16:08:09Z'
adopted_body_hash: null
links: []
---
Repo config (eef70f3) sets the chat scenario to vision: true; the live runtime copy does not have it. models.yaml says a vision scenario routes only to models declared vision: true.

Observed live behaviour without it (2026-11-30): incoming images are captioned (98 described, 3 description timeouts), and chat replies work.

Before deciding: Opus checks what the flag changes on the chat path, for example whether chat then receives the image itself instead of the caption, and the cost per reply. Trade-off to weigh: better understanding of images against more tokens and latency per reply, and more exposure to relay timeouts (one HTTP 524 on 2026-11-30).
