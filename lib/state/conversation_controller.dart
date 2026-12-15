import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../models/models.dart';
import '../services/chat_service.dart';

/// One open conversation: messages, receipts, typing and presence.
class ConversationController extends ChangeNotifier
    with WidgetsBindingObserver {
  ConversationController(this._service, this.conversationId, this.other) {
    WidgetsBinding.instance.addObserver(this);
    _connect();
    _sync();
  }

  final ChatService _service;
  final String conversationId;
  final Profile other;

  final List<Message> messages = [];
  bool loading = true;
  bool otherOnline = false;
  bool otherTyping = false;
  String? error;

  RealtimeChannel? _db;
  RealtimeChannel? _live; // broadcast (typing) + presence (online)
  Timer? _typingOff;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _disposed = false;
  bool _visible = true;

  String get _me => _service.myId;

  void _connect() {
    _db = _service.client
        .channel('conv-db-$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (p) => _onIncoming(Message.fromMap(p.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'receipts',
          callback: (p) {
            final r = p.newRecord;
            if (r.isEmpty || r['user_id'] != other.id) return;
            _applyReceipt(
              r['message_id'] as String,
              r['status'] == 'read'
                  ? ReceiptStatus.read
                  : ReceiptStatus.delivered,
            );
          },
        )
        .subscribe((status, _) {
          // Every (re)connect: pull anything we missed while offline.
          if (status == RealtimeSubscribeStatus.subscribed) _sync();
        });

    _live =
        _service.client.channel(
            'conv-live-$conversationId',
            opts: RealtimeChannelConfig(key: _me),
          )
          ..onBroadcast(event: 'typing', callback: _onTyping)
          ..onPresenceSync((_) => _updatePresence())
          ..subscribe((status, _) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              _live?.track({'at': DateTime.now().toIso8601String()});
            }
          });
  }

  void _updatePresence() {
    final online =
        _live?.presenceState().any((s) => s.key == other.id) ?? false;
    if (online != otherOnline) {
      otherOnline = online;
      if (!online) otherTyping = false;
      _notify();
    }
  }

  void _onTyping(Map<String, dynamic> payload) {
    final inner = payload['payload'];
    final from =
        (inner is Map ? inner['user_id'] : payload['user_id']) as String?;
    if (from != other.id) return;
    otherTyping = true;
    _notify();
    _typingOff?.cancel();
    _typingOff = Timer(const Duration(seconds: 3), () {
      otherTyping = false;
      _notify();
    });
  }

  /// Call on every keystroke; throttled to one broadcast per 2s.
  void notifyTyping() {
    final now = DateTime.now();
    if (now.difference(_lastTypingSent) < const Duration(seconds: 2)) return;
    _lastTypingSent = now;
    _live?.sendBroadcastMessage(event: 'typing', payload: {'user_id': _me});
  }

  /// Load (or reload after reconnect) the latest page and merge it in.
  Future<void> _sync() async {
    try {
      final server = await _service.fetchMessages(conversationId);
      final byId = {for (final m in messages) m.id: m};
      for (final m in server) {
        final existing = byId[m.id];
        byId[m.id] = existing == null ? m : m.copyWith(status: existing.status);
      }
      messages
        ..clear()
        ..addAll(byId.values)
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

      final mine = messages
          .where(
            (m) =>
                m.senderId == _me &&
                m.status != ReceiptStatus.sending &&
                m.status != ReceiptStatus.failed,
          )
          .map((m) => m.id)
          .toList();
      final receipts = await _service.fetchReceipts(mine, other.id);
      for (var i = 0; i < messages.length; i++) {
        final m = messages[i];
        if (m.senderId != _me) continue;
        if (m.status == ReceiptStatus.sending ||
            m.status == ReceiptStatus.failed) {
          continue;
        }
        messages[i] = m.copyWith(status: receipts[m.id] ?? ReceiptStatus.sent);
      }
      error = null;
      _markRead();
      await _retryFailed();
    } catch (_) {
      error = 'You’re offline. Messages will sync when you reconnect.';
    }
    loading = false;
    _notify();
  }

  void _onIncoming(Message m) {
    final i = messages.indexWhere((x) => x.id == m.id);
    if (i >= 0) {
      // Echo of our own optimistic message.
      if (messages[i].status == ReceiptStatus.sending ||
          messages[i].status == ReceiptStatus.failed) {
        // Adopt the server's timestamp so ordering matches across devices.
        messages[i] = m.copyWith(status: ReceiptStatus.sent);
        messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      }
    } else {
      messages.add(
        m.senderId == _me ? m.copyWith(status: ReceiptStatus.sent) : m,
      );
      messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (m.senderId != _me) {
        otherTyping = false;
        _markRead();
      }
    }
    _notify();
  }

  void _applyReceipt(String messageId, ReceiptStatus status) {
    final i = messages.indexWhere((m) => m.id == messageId);
    if (i < 0 || messages[i].status.index >= status.index) return;
    messages[i] = messages[i].copyWith(status: status);
    _notify();
  }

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
    try {
      await _service.sendMessage(m);
      _setStatus(
        m.id,
        ReceiptStatus.sent,
        onlyFrom: {ReceiptStatus.sending, ReceiptStatus.failed},
      );
    } on PostgrestException catch (e) {
      // 23505 = already inserted (retry after a lost response) → treat as sent.
      _setStatus(
        m.id,
        e.code == '23505' ? ReceiptStatus.sent : ReceiptStatus.failed,
        onlyFrom: {ReceiptStatus.sending, ReceiptStatus.failed},
      );
    } catch (_) {
      _setStatus(m.id, ReceiptStatus.failed, onlyFrom: {ReceiptStatus.sending});
    }
  }

  Future<void> retry(String id) async {
    final i = messages.indexWhere((m) => m.id == id);
    if (i < 0) return;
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
    _service.markRead(conversationId).catchError((_) {});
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
    _typingOff?.cancel();
    if (_db != null) _service.client.removeChannel(_db!);
    if (_live != null) _service.client.removeChannel(_live!);
    super.dispose();
  }
}
