| Goal | Status | Notes |
|---|---|---|
| 1 Verify and fix | done | analyze/tests/web build clean. Schema review fixed: members UPDATE policy let users rewrite conversation_id and join any chat (removed), profiles columns restricted, name length cap, start_chat race lock, direct-write revokes. Local DB test skipped: no Docker/Supabase CLI/psql installed. |
| 2 Live check | skipped | env.dart has placeholder keys. |
