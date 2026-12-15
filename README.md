# Pulse

A realtime 1:1 chat app built with **Flutter** and **Supabase** (free tier). It runs on web and Android from one codebase, and it also runs with **no backend at all** in a built-in demo mode.

**Live demo:** https://youngking-joshua.github.io/pulse-chat/ (demo mode, data lives in memory)

## Screenshots
Captured from the demo build in headless Chrome.

| Login | Chats (light) | Chat (light) | Chats (dark) | Chat (dark) |
|---|---|---|---|---|
| <img src="docs/screenshots/login-light.png" width="170"> | <img src="docs/screenshots/chats-light.png" width="170"> | <img src="docs/screenshots/conversation-light.png" width="170"> | <img src="docs/screenshots/chats-dark.png" width="170"> | <img src="docs/screenshots/conversation-dark.png" width="170"> |

## Features
- Email sign-in and one-tap **guest login** (Supabase anonymous auth)
- Direct chats and group chats (2+ other members); live messages that persist, delivered/read ticks (in groups: read once everyone has read), unread badges
- Typing indicator and online status (Realtime broadcast + presence)
- Offline tolerance: failed sends are marked and retried; missed messages are fetched on reconnect
- History pagination (older messages load as you scroll up)
- Light/dark theme with a saved toggle; Inter font; indigo accent
- Search, day separators, Enter-to-send, accessibility labels, AA text contrast

## Architecture

```mermaid
flowchart LR
  subgraph UI[Screens and widgets]
    L[LoginScreen] --> H[HomeScreen]
    H --> CL[ChatListScreen]
    CL --> CV[ConversationScreen]
  end
  subgraph State[ChangeNotifier controllers]
    AC[AuthController]
    CLC[ChatListController]
    CC[ConversationController]
    TC[ThemeController]
  end
  subgraph Contracts[services/chat_backend.dart]
    CB{{ChatBackend}}
    AG{{AuthGateway}}
  end
  UI --> State
  AC --> AG
  CLC --> CB
  CC --> CB
  CB --- SB[SupabaseChatBackend]
  CB --- DB[DemoChatBackend]
  AG --- SA[SupabaseAuthGateway]
  AG --- DA[DemoAuthGateway]
  SB --> PG[(Postgres + RLS)]
  SB --> RT[[Realtime: changes, broadcast, presence]]
```

`main.dart` picks the backend: real keys in `lib/config/env.dart` → Supabase; placeholders → demo. Screens and controllers only see the two interfaces.

### Data model (`supabase/schema.sql`)
`profiles`, `conversations`, `members`, `messages`, `receipts` (delivered/read). Row level security limits everything to conversation members. Clients cannot write `members`, `conversations` or `receipts` directly: `start_chat()`, `create_group()`, `mark_delivered()` and `mark_read()` do it. A trigger on `auth.users` creates a profile on signup, guests included. `messages`, `receipts` and `members` are in the `supabase_realtime` publication.

### Folder layout
```
lib/
  config/    env.example.dart (committed), env.dart (git-ignored)
  models/    plain data classes
  services/  chat_backend.dart (interfaces), supabase_chat_backend.dart, demo_backend.dart
  state/     controllers: auth, theme, chat list, conversation
  screens/   login, home (bottom nav), chat list, new chat, conversation
  widgets/   avatar, bubble, composer, typing indicator, demo badge
  theme/     light/dark ThemeData, spacing/radius tokens
supabase/schema.sql
test/        controller, widget, contrast tests
```

## Run it

### Demo mode (no setup)
```
flutter pub get
cp lib/config/env.example.dart lib/config/env.dart   # placeholders = demo mode
flutter run -d chrome
```
You get a "Demo" badge and three bots (Pulse Bot, Ava Chen, Marcus Lee) that reply with receipts and typing. Ava's chat has 120 messages for trying pagination. Nothing is saved after reload.

### With Supabase
1. Create a free Supabase project and run `supabase/schema.sql` in the SQL editor.
2. Authentication → Providers → enable **Anonymous sign-ins**. For quick demos, turn off **Confirm email**.
3. Put your project URL and anon key in `lib/config/env.dart` (git-ignored, never commit it).
4. `flutter run -d chrome`. Open a second browser profile and sign in as another guest to chat.

### Tests
```
flutter analyze && flutter test          # app
cd tool/schema_tests && npm ci && npm test   # schema.sql on PGlite (RLS, triggers, functions)
```

## Deploying the demo
`.github/workflows/pages.yml` builds the web app in demo mode and deploys it to GitHub Pages on every push to `master`. It uses no secrets.

## Keep-alive (optional)
Supabase pauses free projects after about a week of inactivity. `.github/workflows/keep-alive.yml` pings the database every 3 days through the public `ping()` function. It skips itself unless you add two repository secrets (Settings → Secrets and variables → Actions): `SUPABASE_URL` and `SUPABASE_ANON_KEY`. If the project is paused or unreachable the run fails, so GitHub emails you. GitHub also disables scheduled workflows after 60 days without repository activity.

## Known limits
- The Supabase path has been reviewed and unit-tested through the shared interface, but not yet run end to end against a live project. The schema was reviewed by hand, not executed locally.
- No media, message editing/deleting, or adding/removing group members after creation.
- No push notifications. Realtime works while the app is open.
- Typing and presence channels are keyed by conversation id and are not authorized separately from the database rules.
- Demo mode keeps data in memory only.
- `supabase_flutter` marks `anonKey` as deprecated in favor of `publishableKey`; the legacy anon key still works.
