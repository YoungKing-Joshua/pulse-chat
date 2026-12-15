import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../services/chat_backend.dart';

/// One open conversation (direct or group): messages, receipts, typing and
/// presence. Receipt ticks on our messages are aggregated over the other
/// members: "read" once everyone read it, "delivered" once everyone got it.
class ConversationController extends ChangeNotifier
    with WidgetsBindingObserver {
  ConversationController(
    this._backend,
    this.conversationId, {
    required this.title,
    this.isGroup = false,
  }) {
    WidgetsBinding.instance.addObserver(this);
    _live = _backend.openConversation(
      conversationId,
      LiveHandlers(
        onMessage: _onIncoming,
        onReceipt: _onReceipt,
        onTyping: _onTyping,
        onPresence: _onPresence,
        // Every (re)connect: pull anything we missed while offline.
        onConnected: _sync,
      ),
    );
    _sync();
  }

  static const pageSize = 50;

  final ChatBackend _backend;
  final String conversationId;
  final String title;
  final bool isGroup;

  final List<Message> messages = [];

  /// The other members (not us), by id. Empty until the first sync completes.
  final Map<String, Profile> members = {};
  final Set<String> onlineIds = {};
  final Set<String> typingIds = {};

  bool loading = true;
  bool loadingOlder = false;
  bool hasOlder = true;
  String? error;

  LiveConversation? _live;
  final _typingTimers = <String, Timer>{};
  final _receipts = <String, Map<String, ReceiptStatus>>{};
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;
  bool _visible = true;

  String get _me => _backend.myId;

  bool get otherOnline => onlineIds.isNotEmpty;
  bool get otherTyping => typingIds.isNotEmpty;

  String nameOf(String userId) => members[userId]?.name ?? 'Someone';

  /// Header subtitle: typing / online state for direct chats, member summary
  /// for groups.
  String get statusText {
    if (typingIds.isNotEmpty) {
      final names = typingIds.map(nameOf).toList();
      if (!isGroup) return 'typing…';
      return names.length == 1
          ? '${names.first} is typing…'
          : '${names.join(', ')} are typing…';
    }
    if (!isGroup) return otherOnline ? 'Online' : 'Offline';
    final total = members.length + 1;
    return onlineIds.isEmpty
        ? '$total members'
        : '$total members, ${onlineIds.length} online';
  }

  bool _isPending(Message m) =>
      m.status == ReceiptStatus.sending || m.status == ReceiptStatus.failed;

  void _sort() => messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));

  void _onPresence(Set<String> online) {
    final next = online.where((id) => id != _me).toSet();
    if (next.length == onlineIds.length && next.containsAll(onlineIds)) return;
    onlineIds
      ..clear()
      ..addAll(next);
    typingIds.removeWhere((id) => !onlineIds.contains(id) && !isGroup);
    _notify();
  }

  void _onTyping(String userId) {
    typingIds.add(userId);
    _notify();
    _typingTimers[userId]?.cancel();
    _typingTimers[userId] = Timer(const Duration(seconds: 3), () {
      typingIds.remove(userId);
      _notify();
    });
  }

  /// Call on every keystroke; throttled to one broadcast per 2s.
  void notifyTyping() {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) < const Duration(seconds: 2)) return;
    _lastTypingSent = now;
    _live?.sendTyping();
  }

  // ── receipts ─────────────────────────────────────────────────────────────

  ReceiptStatus _aggregate(String messageId) {
    final others = members.keys;
    final r = _receipts[messageId];
    if (others.isEmpty || r == null) return ReceiptStatus.sent;
    if (others.every((u) => r[u] == ReceiptStatus.read)) {
      return ReceiptStatus.read;
    }
    if (others.every((u) => r[u] != null)) return ReceiptStatus.delivered;
    return ReceiptStatus.sent;
  }

  void _restamp() {
    for (var i = 0; i < messages.length; i++) {
      final m = messages[i];
      if (m.senderId != _me || _isPending(m)) continue;
      messages[i] = m.copyWith(status: _aggregate(m.id));
    }
  }

  void _onReceipt(String messageId, String userId, ReceiptStatus status) {
    final per = _receipts[messageId] ??= {};
    final cur = per[userId];
    if (cur != null && cur.index >= status.index) return; // never downgrade
    per[userId] = status;
    final i = messages.indexWhere((m) => m.id == messageId);
    if (i < 0 || _isPending(messages[i])) return;
    final agg = _aggregate(messageId);
    if (agg != messages[i].status) {
      messages[i] = messages[i].copyWith(status: agg);
      _notify();
    }
  }

  Future<void> _refreshReceipts() async {
    final mine = messages
        .where((m) => m.senderId == _me && !_isPending(m))
        .map((m) => m.id)
        .toList();
    final fetched = await _backend.fetchReceipts(mine);
    fetched.forEach((id, per) {
      final cur = _receipts[id] ??= {};
      per.forEach((u, s) {
        if (cur[u] == null || cur[u]!.index < s.index) cur[u] = s;
      });
    });
    _restamp();
  }

  // ── loading ──────────────────────────────────────────────────────────────

  /// Load (or reload after reconnect) the latest page and merge it in.
  Future<void> _sync() async {
    try {
      final people = await _backend.fetchMembers(conversationId);
      members
        ..clear()
        ..addEntries(
          people.where((p) => p.id != _me).map((p) => MapEntry(p.id, p)),
        );

      final server = await _backend.fetchMessages(
        conversationId,
        limit: pageSize,
      );
      if (loading) hasOlder = server.length >= pageSize;
      final byId = {for (final m in messages) m.id: m};
      for (final m in server) {
        final existing = byId[m.id];
        byId[m.id] = existing == null ? m : m.copyWith(status: existing.status);
      }
      messages
        ..clear()
        ..addAll(byId.values);
      _sort();
      await _refreshReceipts();
      error = null;
      _markRead();
      await _retryFailed();
    } catch (_) {
      error = 'You’re offline. Messages will sync when you reconnect.';
    }
    loading = false;
    _notify();
  }

  /// Fetch the page of history older than what we have.
  Future<void> loadOlder() async {
    if (loadingOlder || !hasOlder || loading || messages.isEmpty) return;
    final firstServer = messages.where((m) => !_isPending(m));
    if (firstServer.isEmpty) return;
    loadingOlder = true;
    _notify();
    try {
      final older = await _backend.fetchMessages(
        conversationId,
        limit: pageSize,
        before: firstServer.first.createdAt,
      );
      hasOlder = older.length >= pageSize;
      final known = {for (final m in messages) m.id};
      messages.addAll(older.where((m) => !known.contains(m.id)));
      _sort();
      await _refreshReceipts();
    } catch (_) {
      error = 'Couldn’t load older messages.';
    }
    loadingOlder = false;
    _notify();
  }

  void _onIncoming(Message m) {
    final i = messages.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      // Echo of our own optimistic message: adopt the server timestamp so
      // ordering matches across devices.
      if (_isPending(messages[i])) {
        messages[i] = m.copyWith(status: ReceiptStatus.sent);
        _sort();
      }
    } else {
      messages.add(
        m.senderId == _me ? m.copyWith(status: ReceiptStatus.sent) : m,
      );
      _sort();
      if (m.senderId != _me) {
        typingIds.remove(m.senderId);
        _markRead();
      }
    }
    _notify();
  }

  // ── sending ──────────────────────────────────────────────────────────────

  Future<void> send(String text) async {
    final body = text.trim();
    if (body.isEmpty) return;
    final m = Message(
      id: const Uuid().v4(),
      conversationId: conversationId,
      senderId: _me,
      body: body,
      createdAt: DateTime.now(),
      status: ReceiptStatus.sending,
    );
    messages.add(m);
    _notify();
    await _push(m);
  }

  Future<void> _push(Message m) async {
    const pending = {ReceiptStatus.sending, ReceiptStatus.failed};
    try {
      await _backend.sendMessage(m);
      _setStatus(m.id, _aggregate(m.id), onlyFrom: pending);
    } catch (e) {
      // Postgres 23505 = already inserted (retry after a lost response).
      final dup = e.toString().contains('23505');
      _setStatus(
        m.id,
        dup ? ReceiptStatus.sent : ReceiptStatus.failed,
        onlyFrom: pending,
      );
    }
  }

  Future<void> retry(String id) async {
    final i = messages.indexWhere((m) => m.id == id);
    if (i < 0 || messages[i].status != ReceiptStatus.failed) return;
    _setStatus(id, ReceiptStatus.sending, onlyFrom: {ReceiptStatus.failed});
    await _push(messages[i]);
  }

  Future<void> _retryFailed() async {
    for (final m
        in messages.where((m) => m.status == ReceiptStatus.failed).toList()) {
      await retry(m.id);
    }
  }

  void _setStatus(
    String id,
    ReceiptStatus s, {
    required Set<ReceiptStatus> onlyFrom,
  }) {
    final i = messages.indexWhere((m) => m.id == id);
    if (i < 0 || !onlyFrom.contains(messages[i].status)) return;
    messages[i] = messages[i].copyWith(status: s);
    _notify();
  }

  void _markRead() {
    if (!_visible) return;
    _backend.markRead(conversationId).catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = state == AppLifecycleState.resumed;
    if (_visible) _sync();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    for (final t in _typingTimers.values) {
      t.cancel();
    }
    _live?.close();
    super.dispose();
  }
}
