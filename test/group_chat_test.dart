import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/models/models.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/chat_list_controller.dart';
import 'package:pulse/state/conversation_controller.dart';

/// Demo backend whose receipts we control. Bot timers are pushed so far out
/// (scale 1e6) that they never fire during a test.
class ManualReceipts extends DemoChatBackend {
  ManualReceipts() : super(botDelayScale: 1000000);
  final Map<String, Map<String, ReceiptStatus>> served = {};

  @override
  Future<Map<String, Map<String, ReceiptStatus>>> fetchReceipts(
    List<String> messageIds,
  ) async => {
    for (final id in messageIds)
      if (served.containsKey(id)) id: Map.of(served[id]!),
  };
}

Future<void> settle([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

ConversationController openCrew(DemoChatBackend b) =>
    ConversationController(b, 'g-crew', title: 'Design Crew', isGroup: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('group conversation', () {
    test('loads members, names and a member/online summary', () async {
      final c = openCrew(DemoChatBackend(botDelayScale: 1000000));
      await settle();
      expect(c.members.keys.toSet(), {'bot-ava', 'bot-marcus', 'bot-sam'});
      expect(c.nameOf('bot-sam'), 'Sam Rivera');
      expect(c.nameOf('nobody'), 'Someone');
      // Ava is offline in the demo; Marcus and Sam are online.
      expect(c.statusText, '4 members, 2 online');
      expect(c.messages, isNotEmpty);
      c.dispose();
    });

    test('ticks aggregate: read only when every member has read', () async {
      final b = ManualReceipts();
      final c = openCrew(b);
      await settle();

      await c.send('standup in 5');
      final id = c.messages.last.id;
      ReceiptStatus status() => c.messages.firstWhere((m) => m.id == id).status;
      expect(status(), ReceiptStatus.sent);

      void serve(Map<String, ReceiptStatus> r) => b.served[id] = r;
      Future<void> resync() async {
        c.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await settle(60);
      }

      serve({'bot-sam': ReceiptStatus.read, 'bot-marcus': ReceiptStatus.read});
      await resync();
      expect(status(), ReceiptStatus.sent, reason: 'Ava has not received it');

      serve({
        'bot-sam': ReceiptStatus.read,
        'bot-marcus': ReceiptStatus.read,
        'bot-ava': ReceiptStatus.delivered,
      });
      await resync();
      expect(status(), ReceiptStatus.delivered);

      serve({
        'bot-sam': ReceiptStatus.read,
        'bot-marcus': ReceiptStatus.read,
        'bot-ava': ReceiptStatus.read,
      });
      await resync();
      expect(status(), ReceiptStatus.read);
      c.dispose();
    });

    test(
      'a direct chat still shows read as soon as the partner reads',
      () async {
        final b = ManualReceipts();
        final c = ConversationController(b, 'c-marcus', title: 'Marcus Lee');
        await settle();
        await c.send('ping');
        final id = c.messages.last.id;
        b.served[id] = {'bot-marcus': ReceiptStatus.read};
        c.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await settle(60);
        expect(
          c.messages.firstWhere((m) => m.id == id).status,
          ReceiptStatus.read,
        );
        expect(c.statusText, 'Online');
        c.dispose();
      },
    );
  });

  group('creating groups (demo backend)', () {
    test('creates a group that shows up in the chat list', () async {
      final b = DemoChatBackend(botDelayScale: 1000000);
      final id = await b.createGroup('  Weekend plans ', [
        'bot-ava',
        'bot-sam',
      ]);
      final chats = await b.fetchChats();
      final g = chats.firstWhere((c) => c.conversationId == id);
      expect(g.isGroup, isTrue);
      expect(g.title, 'Weekend plans');
      expect(g.memberCount, 3);
      expect(g.otherId, isNull);
      final members = await b.fetchMembers(id);
      expect(members.map((p) => p.id), contains(DemoChatBackend.meId));
      expect(members, hasLength(3));
    });

    test('rejects bad input like the real schema does', () async {
      final b = DemoChatBackend(botDelayScale: 1000000);
      expect(
        () => b.createGroup('', ['bot-ava', 'bot-sam']),
        throwsArgumentError,
      );
      expect(
        () => b.createGroup('x' * 61, ['bot-ava', 'bot-sam']),
        throwsArgumentError,
      );
      expect(() => b.createGroup('Pair', ['bot-ava']), throwsArgumentError);
      expect(
        () => b.createGroup('Dupes', ['bot-ava', 'bot-ava']),
        throwsArgumentError,
      );
      expect(
        () => b.createGroup('Ghost', ['bot-ava', 'nobody']),
        throwsArgumentError,
      );
    });

    test('startChat never returns a group and is idempotent', () async {
      final b = DemoChatBackend(botDelayScale: 1000000);
      final first = await b.startChat('bot-sam');
      expect(first, isNot('g-crew'));
      expect(await b.startChat('bot-sam'), first);
      expect(await b.startChat('bot-marcus'), 'c-marcus');
    });

    test(
      'group messages: sender names in the list preview and unread',
      () async {
        final b = DemoChatBackend(botDelayScale: 1000000);
        final list = ChatListController(b);
        await settle();
        final crew = list.chats.firstWhere((c) => c.conversationId == 'g-crew');
        expect(crew.lastSenderName, 'Sam Rivera');
        expect(crew.memberCount, 4);
        list.setQuery('design');
        expect(list.visible.map((c) => c.title), ['Design Crew']);
        list.dispose();
      },
    );

    test('bots reply in a group, each reply attributed to a member', () async {
      final b = DemoChatBackend(botDelayScale: 0);
      final c = openCrew(b);
      await settle();
      final before = c.messages.length;
      await c.send('hello team');
      await settle(120);
      final replies = c.messages.skip(before + 1).toList();
      expect(replies, isNotEmpty);
      expect(replies.every((m) => c.members.containsKey(m.senderId)), isTrue);
      c.dispose();
    });
  });
}
