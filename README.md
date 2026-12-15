# Pulse

Realtime 1:1 chat built with Flutter and Supabase (free tier). Runs on web and Android.

- Email sign-in and guest (anonymous) sign-in
- Live messages, typing indicator, online status, delivered/read ticks, unread badges
- Offline-tolerant: unsent messages retry on reconnect, missed messages are fetched on resubscribe
- Light/dark theme toggle (saved between launches)

## Setup
1. Create a Supabase project and run `supabase/schema.sql` in the SQL editor.
2. Dashboard → Authentication → enable **Anonymous sign-ins**. For a quick demo, turn off "Confirm email".
3. `cp lib/config/env.example.dart lib/config/env.dart` and fill in the URL and anon key (git-ignored).
4. `flutter pub get && flutter run -d chrome`

## Layout
```
lib/
  config/    env.example.dart (committed), env.dart (ignored)
  models/    plain data classes
  services/  ChatService: all Supabase calls
  state/     ChangeNotifier controllers (auth, theme, chat list, conversation)
  screens/   login, home (bottom nav), chat list, new chat, conversation
  widgets/   avatar, bubble, composer, typing indicator
  theme/     light/dark ThemeData
supabase/schema.sql
```
