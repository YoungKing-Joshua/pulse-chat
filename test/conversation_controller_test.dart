import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse/models/models.dart';
import 'package:pulse/services/demo_backend.dart';
import 'package:pulse/state/conversation_controller.dart';

/// Demo backend that can be switched "offline" (sends and fetches throw).
class FlakyBackend extends DemoChatBackend {
  FlakyBackend() : super(botDelayScale: 0);
  bool offline = false;

  @override
  Future<void> sendMessage(Message m) {
    if (offline) throw Exception('network down');
    return super.sendMessage(m);
  }

  @override
  Future<List<Message>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) {
    if (offline) throw Exception('network down');
    return super.fetchMessages(conversationId, limit: limit, before: before);
  }
}

Future<void> settle([int ms = 40]) =>
    Future<void>.delayed(Duration(milliseconds: ms));

Profile bot(String id, String name) =>
    Profile(id: id, name: name, isGuest: false);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('message ordering', () {
    test('messages stay sorted and unique after send + bot reply', () async {
      final backend = DemoChatBackend(botDelayScale: 0);
      final c = ConversationController(
        backend,
        'c-marcus',
        bot('bot-marcus', 'Marcus Lee'),
      );
      await settle();
      final before = c.messages.length;

      await c.send('first');
      await c.send('second');
      await settle(100);

      expect(c.messages.length, before + 4); // 2 sent + 2 bot replies
      final times = c.messages.map((m) => m.createdAt).toList();
      expect(times, orderedEquals([...times]..sort()));
      expect(c.messages.map((m) => m.id).toSet().length, c.messages.length);
      expect(c.messages.where((m) => m.body == 'first'), hasLength(1));
      c.dispose();
    });

    test(
      'own message echo adopts the server status (sent, not sending)',
      () async {
        final backend = DemoChatBackend(botDelayScale: 0);
        final c = ConversationController(
          backend,
          'c-marcus',
          bot('bot-marcus', 'Marcus Lee'),
        );
        await settle();
        await c.send('hello');
        final mine = c.messages.firstWhere((m) => m.body == 'hello');
        expect(
          mine.status.index,
          greaterThanOrEqualTo(ReceiptStatus.sent.index),
        );
        c.dispose();
      },
    );
  });

  group('offline retry', () {
    test('failed send is marked failed, then retried on reconnect', () async {
      final backend = FlakyBackend();
      final c = ConversationController(
        backend,
        'c-marcus',
        bot('bot-marcus', 'Marcus Lee'),
      );
      await settle();

      backend.offline = true;
      await c.send('sent while offline');
      var m = c.messages.firstWhere((m) => m.body == 'sent while offline');
      expect(m.status, ReceiptStatus.failed);

      // Back online; the app resumes and re-syncs, which retries failed sends.
      backend.offline = false;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle(100);

      m = c.messages.firstWhere((m) => m.body == 'sent while offline');
      expect(m.status.index, greaterThanOrEqualTo(ReceiptStatus.sent.index));
      expect(
        c.messages.where((m) => m.body == 'sent while offline'),
        hasLength(1),
      );
      c.dispose();
    });

    test('tap-to-retry sends a failed message exactly once', () async {
      final backend = FlakyBackend();
      final c = ConversationController(
        backend,
        'c-marcus',
        bot('bot-marcus', 'Marcus Lee'),
      );
      await settle();
      backend.offline = true;
      await c.send('retry me');
      final id = c.messages.firstWhere((m) => m.body == 'retry me').id;

      backend.offline = false;
      await c.retry(id);
      await c.retry(id); // second tap is a no-op: no longer failed
      await settle(60);

      expect(c.messages.where((m) => m.body == 'retry me'), hasLength(1));
      expect(
        (await backend.fetchMessages('c-marcus'))
            .where((m) => m.body == 'retry me'),
        hasLength(1),
      );
      c.dispose();
    });

    test('offline sync shows an error banner, then clears it', () async {
      final backend = FlakyBackend()..offline = true;
      final c = ConversationController(
        backend,
        'c-marcus',
        bot('bot-marcus', 'Marcus Lee'),
      );
      await settle();
      expect(c.error, isNotNull);
      expect(c.loading, isFalse);

      backend.offline = false;
      c.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await settle();
      expect(c.error, isNull);
      expect(c.messages, isNotEmpty);
      c.dispose();
    });
  });

  group('history pagination', () {
    test('loads pages of older messages until exhausted', () async {
      final backend = DemoChatBackend(botDelayScale: 0);
      final c = ConversationController(
        backend,
        'c-ava',
        bot('bot-ava', 'Ava Chen'),
      );
      await settle();
      expect(c.messages.length, ConversationController.pageSize);
      expect(c.hasOlder, isTrue);

      await c.loadOlder();
      expect(c.messages.length, 100);
      await c.loadOlder();
      expect(c.messages.length, 120);
      expect(c.hasOlder, isFalse);

      final times = c.messages.map((m) => m.createdAt).toList();
      expect(times, orderedEquals([...times]..sort()));
      expect(c.messages.map((m) => m.id).toSet().length, 120);
      c.dispose();
    });

    test('a short conversation has no older history', () async {
      final backend = DemoChatBackend(botDelayScale: 0);
      final c = ConversationController(
        backend,
        'c-marcus',
        bot('bot-marcus', 'Marcus Lee'),
      );
      await settle();
      expect(c.hasOlder, isFalse);
      c.dispose();
    });
  });
}
