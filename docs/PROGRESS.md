| Goal | Status | Notes |
|---|---|---|
| 1 Verify and fix | done | analyze/tests/web build clean. Schema review fixed: members UPDATE policy let users rewrite conversation_id and join any chat (removed), profiles columns restricted, name length cap, start_chat race lock, direct-write revokes. Local DB test skipped: no Docker/Supabase CLI/psql installed. |
| 2 Live check | skipped | env.dart has placeholder keys. |
| 3 Demo mode | done | ChatBackend/AuthGateway interfaces; SupabaseChatBackend and in-memory DemoChatBackend (bots: Pulse Bot, Ava Chen, Marcus Lee with receipts, typing, presence). Auto-selected when env.dart has placeholders; "Demo" badge on login and chat list. |
| 4 Core tests | done | 14 tests: ordering/dedup, offline retry (auto + tap, no duplicates), unread counts, list search, theme persistence, pagination logic. |
