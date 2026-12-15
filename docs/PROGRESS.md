| Goal | Status | Notes |
|---|---|---|
| 1 Verify and fix | done | analyze/tests/web build clean. Schema review fixed: members UPDATE policy let users rewrite conversation_id and join any chat (removed), profiles columns restricted, name length cap, start_chat race lock, direct-write revokes. Local DB test skipped: no Docker/Supabase CLI/psql installed. |
| 2 Live check | skipped | env.dart has placeholder keys. |
| 3 Demo mode | done | ChatBackend/AuthGateway interfaces; SupabaseChatBackend and in-memory DemoChatBackend (bots: Pulse Bot, Ava Chen, Marcus Lee with receipts, typing, presence). Auto-selected when env.dart has placeholders; "Demo" badge on login and chat list. |
| 4 Core tests | done | 14 tests: ordering/dedup, offline retry (auto + tap, no duplicates), unread counts, list search, theme persistence, pagination logic. |
| 5 Polish | done | Tokens (spacing/radii/44px tap size), AA contrast fixes + contrast tests (accentText, darker muted), semantics labels (bubbles, chat tiles, send, typing), day separators, Enter-to-send, error banners with Retry, 760px content cap on web. |
| 6 History pagination | done | Pages of 50 via before-cursor on both backends; scroll-near-top loads older, spinner at top, dedup + ordering kept. Controller + widget tests (120-message demo chat). |
| 8 Pages deploy | done | .github/workflows/pages.yml builds in demo mode and deploys; Pages enabled via gh (build_type=workflow); first run succeeded. Live: https://youngking-joshua.github.io/pulse-chat/ |
| 7 README | done | Overview, mermaid architecture, setup, demo mode, screenshots (headless Chrome of the demo build), known limits. Also fixed login logo stretching full width (found via screenshot). |
| Note | fixed | A pagination UI test depended on time of day (a day separator could appear in the first page) and broke CI once; now asserts on Ava's unique oldest message. |
| 1 Schema tests | done | tool/schema_tests: PGlite + Supabase stubs (auth.users, auth.uid(), roles, publication). 31 tests: signup trigger incl. guests, start_chat idempotent, RLS isolation, no joining/faking receipts, unread counts. Mutation-checked (3 re-introduced bugs are caught). Added to CI (.github/workflows/ci.yml). Finding: the old members UPDATE policy WAS exploitable via an UPDATE without WHERE (outsider joined a chat); already fixed earlier, now covered by a test. No new schema bugs. |
