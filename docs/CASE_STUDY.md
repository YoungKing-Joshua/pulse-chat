# Pulse: a realtime chat app, and what I can and can't vouch for

Live demo (runs entirely in memory, no backend): https://youngking-joshua.github.io/pulse-chat/
Code: https://github.com/YoungKing-Joshua/pulse-chat

## The problem

I wanted one portfolio project that shows more than screens. Chat is a good test: it needs a data model with real access rules, realtime updates, and it has to behave when the network doesn't. I also wanted it cheap to run, so the constraints were Flutter, Supabase's free tier, and a web build anyone can open.

A second problem showed up early: a recruiter who clicks the link shouldn't need a Supabase project, and I didn't have one yet. That shaped the biggest design decision below.

## What it does

- Email sign-in, or one tap as a guest (Supabase anonymous auth).
- Direct chats and group chats, live messages that persist, unread badges, search.
- Delivered and read ticks, a typing indicator, and online status.
- Failed sends are marked and retried; missed messages are fetched when the connection comes back; older history loads as you scroll up.
- Light and dark theme, a profile and settings screen, and a demo mode with friendly bots.

## Architecture

```
Screens → ChangeNotifier controllers → ChatBackend / AuthGateway (interfaces)
                                          ├─ SupabaseChatBackend  → Postgres (RLS) + Realtime
                                          └─ DemoChatBackend      → in-memory bots
```

- **State management is deliberately small.** Four `ChangeNotifier` controllers (auth, theme, chat list, one conversation) and one `InheritedWidget` to reach them. No state package. For an app this size I'd rather have code that's easy to read than a framework to explain.
- **Everything the UI needs from a backend is one interface.** The Supabase code and the demo code both implement it. That's what made demo mode cheap: the demo bot talks to the same controller code paths as the real backend, including receipts, typing and presence. It also means the controller tests run against the demo backend with no network.
- **Security lives in the database, not the client.** Row level security on every table. Clients can read what they're members of and insert their own messages, and that's it. Creating chats, adding members and writing receipts go through `security definer` functions (`start_chat`, `create_group`, `mark_delivered`, `mark_read`) that use `auth.uid()` and never trust a user id from the client.
- **Typing and online status don't touch the database.** They use Realtime broadcast and presence channels, so they cost no writes.

## Decisions and trade-offs

**Receipts as functions, not table writes.** If clients could insert receipts directly, anyone could mark a message "read" on someone else's behalf. Routing writes through `mark_read()` means a receipt can only ever be for `auth.uid()`. The cost is an extra round trip and a function to maintain.

**Group ticks are aggregated on the client.** In a group a message is "read" only once every other member has read it, and "delivered" once all have received it. I store one receipt per member and compute the tick in the controller. It's simple and correct, but it does mean the client needs the member list, and a very large group would mean a lot of receipt rows. I capped groups at 50 members to keep that bounded.

**Client-generated message ids.** The app creates the UUID before sending. That makes retries safe: if a response is lost and the app retries, the duplicate insert fails with a unique violation, which I treat as "already sent". The price is that the client picks its own ids, which is fine here because the primary key is the only thing it controls.

**Offline handling is "refetch the latest page on reconnect".** Simple, and good for short outages. Its weakness is below.

**Demo mode instead of a mock backend only in tests.** I put real effort into the in-memory backend (bots with delays, offline-style behaviour from one of them, a group, 120 messages of history for paging). I think it's the difference between a link that gets opened and a README that gets skimmed. The trade-off is that I now maintain two implementations, and the demo can hide a Supabase bug by being too forgiving.

**Testing the SQL without Supabase.** I couldn't install Docker or the Supabase CLI, so I ran `schema.sql` in PGlite (Postgres compiled to run in Node), with small stand-ins for what Supabase provides (`auth.users`, `auth.uid()`, the `anon` and `authenticated` roles, the realtime publication). The tests switch roles and check what each user can and can't do. I also broke the schema on purpose three ways (re-adding a bad policy, dropping the sender check, dropping the membership check in `mark_read`) and confirmed the tests fail. A test that can't fail isn't worth much.

## What the tests found

These are real, and I'm including them because they're the most honest evidence that the testing did something:

- **A privilege hole in `members`.** I had an update policy on that table so users could bump their own `last_read_at`. It also let them rewrite `conversation_id`. A bare `UPDATE members SET conversation_id = <someone else's chat>` (no `WHERE`) made an outsider a member of a private chat, because Postgres only applies the SELECT policy to the new row when the statement reads columns. I removed client writes to that table entirely. The first version of my test used a `WHERE` clause and passed against the vulnerable policy; I only caught that when I reintroduced the bug to check the test.
- **A `CHECK` that didn't check.** `CHECK (kind = 'direct' OR char_length(title) BETWEEN 1 AND 60)` passes when `title` is NULL, because the expression evaluates to NULL, not false. Groups could be created with no title. Fixed with an explicit `title IS NOT NULL`.
- **A flaky test of mine** that depended on the time of day (a date separator appeared when the newest 50 seeded messages crossed midnight). It broke CI once. Fixed by asserting on a unique message instead.
- **Android release builds had no internet permission.** Only the debug and profile manifests declared it. Found by reading, not by building, which brings me to the next section.
- **A layout bug** (the login logo stretched across the screen) that I only noticed because I took screenshots of the built web app.

## What I tested, and what I did not

This is the part I most want to be straight about.

**Tested, and how:**
- The database schema, row level security, triggers and functions: **42 tests** on PGlite, with role switching, run in CI.
- App logic: **39 Flutter tests** covering message ordering, de-duplication, offline retry, unread counts, group receipt aggregation, pagination, theme persistence, the settings and new-group screens, and WCAG contrast of the colour pairs.
- The web build in demo mode: built in CI, deployed to GitHub Pages, and driven in headless Chrome to take the screenshots in the README.

**Not tested live, so treat as unproven:**
- **Anything against a real Supabase project.** I haven't created one yet. That means the Supabase code path has never run: Realtime subscriptions, the realtime RLS filter, presence and broadcast, anonymous sign-in, email sign-up, and the PostgREST embedded select I use to load group members. The schema tests prove the SQL behaves as I intend on plain Postgres; they don't prove Supabase configures it the same way. My stand-ins imitate Supabase and could differ from it.
- **A real second device or user.** Two browsers talking to each other through a real backend is the check I most want to do, and haven't.
- **Android.** There's no Android SDK on my machine, so I have never built or run the APK. I wrote the icon, splash and manifest changes without being able to verify them.
- **Real phones, slow networks and screen readers.** I added accessibility labels and checked contrast numerically; I haven't used it with TalkBack or VoiceOver.

## Known limitations

- **A reconnect gap.** After an outage the app refetches the latest 50 messages and merges them. If more than 50 arrived while you were away, the ones in the middle are skipped. The fix is to fetch everything newer than the last message I have.
- **Any signed-in user can list every profile.** That's how search works, but it means display names are visible to all users, guests included. Fine for a demo, not for a real product.
- **Typing and presence channels aren't authorised separately.** Anyone who knows a conversation id could listen to typing events. Message content is still protected by the database rules.
- **No abuse protection.** Anonymous sign-in has no rate limiting beyond Supabase's defaults.
- **Groups are create-only.** No adding or removing members, and no leaving.
- **No push notifications.** Realtime works while the app is open.
- **The free tier pauses inactive projects.** I added an optional keep-alive workflow for that; it does nothing unless secrets are configured.

## What I'd do next

1. Create the Supabase project and run the two-user check end to end. Fix whatever breaks; I'd expect something to.
2. Close the reconnect gap by fetching since the last known message, with a test that sends 60 messages while "offline".
3. Add group member management and a leave action, with schema tests first.
4. Build and run the Android app on a real device.
5. Replace profile search with something less open (for example, find people by exact handle).
6. Push notifications through an Edge Function.

## A note on how I built it

I built this with an AI coding assistant (Claude Code) doing most of the typing, working from requirements I wrote. That's the reason I put so much weight on the tests, on breaking my own schema to check the tests could fail, and on the section above about what has and hasn't actually been run.
