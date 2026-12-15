import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import 'chat_backend.dart';

class _Sub implements Subscription {
  _Sub(this._onCancel);
  final VoidCallback _onCancel;
  @override
  void cancel() => _onCancel();
}

class _DemoLive implements LiveConversation {
  _DemoLive(this.conversationId, this.otherId, this.h, this._onClose);
  final String conversationId;
  final String otherId;
  final LiveHandlers h;
  final void Function(_DemoLive) _onClose;
  @override
  void sendTyping() {}
  @override
  void close() => _onClose(this);
}

class _Conv {
  _Conv(this.id, this.otherId, this.lastRead);
  final String id;
  final String otherId;
  DateTime lastRead;
}

/// In-memory backend with friendly bots, so the app runs with no Supabase.
/// Data lives only until the page/app is reloaded.
class DemoChatBackend implements ChatBackend {
  DemoChatBackend({this.botDelayScale = 1.0}) {
    _seed();
  }

  /// Multiplies every bot delay. Tests pass 0 for instant replies.
  final double botDelayScale;

  static const meId = 'demo-me';

  /// Oldest message in Ava's 120-message history (used by the paging test).
  static const firstAvaMessage = 'This is the start of your chat with Ava.';
  static const _bots = <String, ({String name, bool online})>{
    'bot-pulse': (name: 'Pulse Bot', online: true),
    'bot-ava': (name: 'Ava Chen', online: false),
    'bot-marcus': (name: 'Marcus Lee', online: true),
  };

  final _convs = <String, _Conv>{};
  final _messages = <String, List<Message>>{};
  final _botReceipts = <String, ReceiptStatus>{};
  final _watchers = <VoidCallback>[];
  final _lives = <_DemoLive>[];
  final _rng = Random(7);
  int _seq = 0;

  @override
  bool get isDemo => true;
  @override
  String get myId => meId;

  // ───────── seed data ─────────

  void _seed() {
    final now = DateTime.now();
    _addConv(
      'c-pulse',
      'bot-pulse',
      [
        (
          'bot-pulse',
          'Hi! I’m Pulse Bot 👋 This is a demo with no backend, so everything lives in memory.',
          30,
        ),
        (
          'bot-pulse',
          'Try sending me a message, then watch the ticks, typing dots and online dot. Say “help” for ideas.',
          29,
        ),
      ],
      now,
      unread: 2,
    );
    _addConv('c-ava', 'bot-ava', [
      for (var i = 0; i < 120; i++)
        (
          i.isEven ? 'bot-ava' : meId,
          i == 0 ? firstAvaMessage : _history[i % _history.length],
          60 * 24 * 3 - i * 7,
        ),
    ], now);
    _addConv('c-marcus', 'bot-marcus', [
      (meId, 'Are we still on for the demo tomorrow?', 600),
      ('bot-marcus', 'Yes! Sending the slides tonight.', 590),
    ], now);
  }

  static const _history = [
    'Did you see the new design tokens?',
    'Yes, the indigo accent looks great in dark mode.',
    'Rounded bubbles really help.',
    'Agreed. Shipping the chat list today.',
    'Nice. Unread badges next?',
    'Already done 🎉',
    'Can you check contrast on the grey bubbles?',
    'Checked, passes AA.',
  ];

  void _addConv(
    String id,
    String otherId,
    List<(String, String, int)> msgs,
    DateTime now, {
    int unread = 0,
  }) {
    // Entries are (sender, body, minutesAgo); build chronologically.
    final sorted = [...msgs]..sort((a, b) => b.$3.compareTo(a.$3));
    final list = <Message>[
      for (final (sender, body, ago) in sorted)
        Message(
          id: 'seed-$id-${_seq++}',
          conversationId: id,
          senderId: sender,
          body: body,
          createdAt: now.subtract(Duration(minutes: ago)),
          status: ReceiptStatus.read,
        ),
    ];
    _messages[id] = list;
    for (final m in list) {
      if (m.senderId == meId) _botReceipts[m.id] = ReceiptStatus.read;
    }
    // `unread` newest bot messages are unread.
    final fromBot = list.where((m) => m.senderId != meId).toList();
    final lastRead = unread > 0 && fromBot.length >= unread
        ? fromBot[fromBot.length - unread].createdAt.subtract(
            const Duration(milliseconds: 1),
          )
        : now;
    _convs[id] = _Conv(id, otherId, lastRead);
  }

  // ───────── reads ─────────

  Profile _profile(String id) =>
      Profile(id: id, name: _bots[id]!.name, isGuest: false);

  @override
  Future<List<ChatSummary>> fetchChats() async {
    final out = <ChatSummary>[];
    for (final c in _convs.values) {
      final msgs = _messages[c.id]!;
      final last = msgs.isEmpty ? null : msgs.last;
      out.add(
        ChatSummary(
          conversationId: c.id,
          otherId: c.otherId,
          otherName: _bots[c.otherId]!.name,
          otherIsGuest: false,
          lastBody: last?.body,
          lastAt: last?.createdAt ?? DateTime.now(),
          lastSender: last?.senderId,
          unread: msgs
              .where(
                (m) => m.senderId != meId && m.createdAt.isAfter(c.lastRead),
              )
              .length,
        ),
      );
    }
    out.sort((a, b) => b.lastAt.compareTo(a.lastAt));
    return out;
  }

  @override
  Future<List<Profile>> searchProfiles(String query) async {
    final q = query.trim().toLowerCase();
    return [
      for (final id in _bots.keys)
        if (q.isEmpty || _bots[id]!.name.toLowerCase().contains(q))
          _profile(id),
    ];
  }

  String _myName = 'Demo User';

  @override
  Future<Profile> fetchMyProfile() async =>
      Profile(id: meId, name: _myName, isGuest: false);

  @override
  Future<void> updateDisplayName(String name) async {
    final n = name.trim();
    if (n.isEmpty || n.length > 40) {
      throw ArgumentError('Name must be 1–40 characters.');
    }
    _myName = n;
  }

  @override
  Future<String> startChat(String otherId) async {
    for (final c in _convs.values) {
      if (c.otherId == otherId) return c.id;
    }
    final id = 'c-${_seq++}';
    _convs[id] = _Conv(id, otherId, DateTime.now());
    _messages[id] = [];
    _notifyWatchers();
    return id;
  }

  @override
  Future<List<Message>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) async {
    var list = _messages[conversationId] ?? const <Message>[];
    if (before != null) {
      list = list.where((m) => m.createdAt.isBefore(before)).toList();
    }
    final start = max(0, list.length - limit);
    return List.of(list.sublist(start));
  }

  @override
  Future<Map<String, ReceiptStatus>> fetchReceipts(
    List<String> messageIds,
    String userId,
  ) async => {
    for (final id in messageIds)
      if (_botReceipts.containsKey(id)) id: _botReceipts[id]!,
  };

  // ───────── writes ─────────

  @override
  Future<void> sendMessage(Message m) async {
    final stored = Message(
      id: m.id,
      conversationId: m.conversationId,
      senderId: m.senderId,
      body: m.body,
      createdAt: DateTime.now(),
    );
    _messages[m.conversationId]!.add(stored);
    _emitMessage(stored);
    _notifyWatchers();
    _botRespond(stored);
  }

  @override
  Future<void> markDelivered([String? conversationId]) async {}

  @override
  Future<void> markRead(String conversationId) async {
    final c = _convs[conversationId];
    if (c == null) return;
    c.lastRead = DateTime.now();
    _notifyWatchers();
  }

  // ───────── realtime ─────────

  @override
  Subscription watchChats(VoidCallback onChange) {
    _watchers.add(onChange);
    return _Sub(() => _watchers.remove(onChange));
  }

  @override
  LiveConversation openConversation(
    String conversationId,
    String otherId,
    LiveHandlers handlers,
  ) {
    final live = _DemoLive(conversationId, otherId, handlers, _lives.remove);
    _lives.add(live);
    scheduleMicrotask(() {
      if (!_lives.contains(live)) return;
      handlers.onPresence(_bots[otherId]?.online ?? false);
    });
    return live;
  }

  void _notifyWatchers() {
    for (final w in List.of(_watchers)) {
      w();
    }
  }

  Iterable<_DemoLive> _liveFor(String convId) =>
      _lives.where((l) => l.conversationId == convId).toList();

  void _emitMessage(Message m) {
    for (final l in _liveFor(m.conversationId)) {
      l.h.onMessage(m);
    }
  }

  // ───────── the bot ─────────

  Duration _d(int ms) => Duration(milliseconds: (ms * botDelayScale).round());

  void _botRespond(Message mine) {
    final conv = _convs[mine.conversationId]!;
    final botId = conv.otherId;
    final bot = _bots[botId]!;

    void receipt(ReceiptStatus s) {
      _botReceipts[mine.id] = s;
      for (final l in _liveFor(conv.id)) {
        l.h.onReceipt(mine.id, s);
      }
    }

    Timer(_d(500), () => receipt(ReceiptStatus.delivered));
    // Offline bots (Ava) take longer to notice, like a real person would.
    final readAt = bot.online ? 1100 : 4000;
    Timer(_d(readAt), () => receipt(ReceiptStatus.read));
    final typingStart = readAt + 300;
    for (var t = typingStart; t < typingStart + 1800; t += 1000) {
      Timer(_d(t), () {
        for (final l in _liveFor(conv.id)) {
          l.h.onTyping();
        }
      });
    }
    Timer(_d(typingStart + 2000), () {
      final reply = Message(
        id: 'bot-${_seq++}',
        conversationId: conv.id,
        senderId: botId,
        body: _replyFor(botId, mine.body),
        createdAt: DateTime.now(),
      );
      _messages[conv.id]!.add(reply);
      _emitMessage(reply);
      _notifyWatchers();
    });
  }

  String _replyFor(String botId, String text) {
    final t = text.toLowerCase();
    bool has(List<String> words) => words.any(t.contains);

    if (botId == 'bot-pulse') {
      if (has(['help', '?'])) {
        return 'Things to try: toggle dark mode (top right), search the chat list, start a new chat with the pencil, scroll up in Ava’s chat to load older messages.';
      }
      if (has(['hi', 'hello', 'hey'])) return 'Hey! 👋 Great to meet you.';
      if (has(['theme', 'dark', 'light'])) {
        return 'Both themes use the same indigo accent. Try the toggle in the app bar.';
      }
      if (has(['supabase', 'backend', 'real'])) {
        return 'The real app uses Supabase Realtime and Postgres. This demo swaps in an in-memory backend behind the same interface.';
      }
      if (has(['flutter', 'web'])) {
        return 'Built with Flutter, so the same code runs on web and Android.';
      }
      if (has(['thanks', 'thank'])) return 'Anytime! 💜';
    }
    const generic = [
      'Sounds good!',
      'Haha, nice 😄',
      'Got it, thanks for letting me know.',
      'Interesting, tell me more.',
      'Can we pick this up in a bit?',
      'Love that idea.',
    ];
    return generic[_rng.nextInt(generic.length)];
  }
}

/// Instant "sign-in" for demo mode. Any credentials work.
class DemoAuthGateway implements AuthGateway {
  final _controller = StreamController<void>.broadcast();
  bool _signedIn = false;
  bool _guest = false;
  String? _email;

  @override
  Stream<void> get changes => _controller.stream;
  @override
  bool get signedIn => _signedIn;
  @override
  bool get isGuest => _guest;
  @override
  String? get email => _email;

  void _set(bool signedIn, {bool guest = false, String? email}) {
    _signedIn = signedIn;
    _guest = guest;
    _email = email;
    _controller.add(null);
  }

  @override
  Future<void> signInGuest() async => _set(true, guest: true);

  @override
  Future<void> signIn(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const AuthFailure('Enter any email and password for the demo.');
    }
    _set(true, email: email.trim());
  }

  @override
  Future<void> signUp(String name, String email, String password) =>
      signIn(email, password);

  @override
  Future<void> signOut() async => _set(false);
}
