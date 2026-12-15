import 'package:material_ui/material_ui.dart';

import '../app_scope.dart';
import '../state/chat_list_controller.dart';
import 'chat_list_screen.dart';
import 'settings_screen.dart';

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
    _chats ??= ChatListController(AppScope.of(context).backend);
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
          const SettingsScreen(),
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
