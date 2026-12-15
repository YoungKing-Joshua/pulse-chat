import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/models/models.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/chat_list_controller.dart';
import 'package:pulse/state/theme_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> settle([int ms = 60]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('unread counts', () {
    test('seed data has unread; markRead clears it', () async {
      final b = DemoChatBackend(botDelayScale: 0);
      var chats = await b.fetchChats();
      expect(chats.firstWhere((c) => c.conversationId == 'c-pulse').unread, 2);
      expect(chats.firstWhere((c) => c.conversationId == 'c-marcus').unread, 0);

      await b.markRead('c-pulse');
      chats = await b.fetchChats();
      expect(chats.firstWhere((c) => c.conversationId == 'c-pulse').unread, 0);
    });

    test('a reply in a closed conversation adds one unread', () async {
      final b = DemoChatBackend(botDelayScale: 0);
      await b.sendMessage(
        Message(
          id: 'ping-1',
          conversationId: 'c-marcus',
          senderId: DemoChatBackend.meId,
          body: 'ping',
          createdAt: DateTime.now(),
        ),
      );
      await settle();
      final chats = await b.fetchChats();
      expect(chats.firstWhere((c) => c.conversationId == 'c-marcus').unread, 1);
    });

    test('chat list controller totals unread and sorts newest first', () async {
      final b = DemoChatBackend(botDelayScale: 0);
      final list = ChatListController(b);
      await settle();
      expect(list.totalUnread, 2);
      final times = list.chats.map((c) => c.lastAt).toList();
      expect(times, orderedEquals([...times]..sort((a, b) => b.compareTo(a))));
      list.dispose();
    });

    test('search filters by name and last message', () async {
      final b = DemoChatBackend(botDelayScale: 0);
      final list = ChatListController(b);
      await settle();
      list.setQuery('marcus');
      expect(list.visible.map((c) => c.otherName), ['Marcus Lee']);
      list.setQuery('slides');
      expect(list.visible.map((c) => c.otherName), ['Marcus Lee']);
      list.setQuery('zzz');
      expect(list.visible, isEmpty);
      list.dispose();
    });
  });

  group('theme persistence', () {
    testWidgets('toggle is saved and restored', (tester) async {
      SharedPreferences.setMockInitialValues({});
      var theme = await ThemeController.load();
      expect(theme.mode, ThemeMode.system);

      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );

      await tester.runAsync(() => theme.toggle(ctx)); // light → dark
      expect(theme.mode, ThemeMode.dark);

      theme = await tester.runAsync(ThemeController.load) as ThemeController;
      expect(theme.mode, ThemeMode.dark);

      await tester.runAsync(() => theme.toggle(ctx)); // dark → light
      theme = await tester.runAsync(ThemeController.load) as ThemeController;
      expect(theme.mode, ThemeMode.light);
    });

    test('ignores a corrupt saved value', () async {
      SharedPreferences.setMockInitialValues({'theme_mode': 'purple'});
      expect((await ThemeController.load()).mode, ThemeMode.system);
    });
  });
}
