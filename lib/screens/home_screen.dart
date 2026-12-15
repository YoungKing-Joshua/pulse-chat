import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../state/chat_list_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar.dart';
import 'chat_list_screen.dart';

/// Signed-in shell: bottom navigation between Chats and Settings.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  ChatListController? _chats;
  int _tab = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chats ??= ChatListController(AppScope.of(context).service);
  }

  @override
  void dispose() {
    _chats?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          ChatListScreen(controller: _chats!),
          const _SettingsTab(),
        ],
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: _chats!,
        builder: (_, _) {
          final unread = _chats!.chats.fold<int>(0, (s, c) => s + c.unread);
          return NavigationBar(
            selectedIndex: _tab,
            onDestinationSelected: (i) => setState(() => _tab = i),
            destinations: [
              NavigationDestination(
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.chat_bubble_outline_rounded),
                ),
                selectedIcon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text('$unread'),
                  child: const Icon(Icons.chat_bubble_rounded),
                ),
                label: 'Chats',
              ),
              const NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsTab extends StatelessWidget {
  const _SettingsTab();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final auth = scope.auth;
    final name = auth.isGuest ? 'Guest' : (auth.user?.email ?? 'You');
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Settings',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 20),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Avatar(name: name),
            title: Text(
              name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              auth.isGuest ? 'Guest session' : 'Signed in',
              style: TextStyle(color: context.pulse.muted),
            ),
          ),
          const Divider(height: 32),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dark mode'),
            secondary: Icon(
              dark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            ),
            value: dark,
            activeThumbColor: context.pulse.accent,
            onChanged: (_) => scope.theme.toggle(context),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Sign out'),
            onTap: auth.signOut,
          ),
        ],
      ),
    );
  }
}
