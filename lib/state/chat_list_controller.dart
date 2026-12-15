import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import '../services/chat_service.dart';

/// Chat list + live updates. Refetches when a message arrives, when the
/// realtime socket (re)subscribes, and when the app returns to foreground.
class ChatListController extends ChangeNotifier with WidgetsBindingObserver {
  ChatListController(this._service) {
    WidgetsBinding.instance.addObserver(this);
    _listen();
    refresh();
  }

  final ChatService _service;
  RealtimeChannel? _channel;
  Timer? _debounce;
  bool _disposed = false;

  List<ChatSummary> chats = const [];
  bool loading = true;
  String? error;
  String query = '';

  List<ChatSummary> get visible => query.trim().isEmpty
      ? chats
      : chats
            .where(
              (c) =>
                  c.otherName.toLowerCase().contains(
                    query.trim().toLowerCase(),
                  ) ||
                  (c.lastBody ?? '').toLowerCase().contains(
                    query.trim().toLowerCase(),
                  ),
            )
            .toList();

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void _listen() {
    _channel = _service.client
        .channel('chat-list-${_service.myId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) => _scheduleRefresh(markDelivered: true),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'members',
          callback: (_) => _scheduleRefresh(),
        )
        .subscribe((status, _) {
          // Fires on first connect and on every reconnect → catches up missed messages.
          if (status == RealtimeSubscribeStatus.subscribed) {
            _scheduleRefresh(markDelivered: true);
          }
        });
  }

  void _scheduleRefresh({bool markDelivered = false}) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (markDelivered) {
        try {
          await _service.markDelivered();
        } catch (_) {}
      }
      await refresh();
    });
  }

  Future<void> refresh() async {
    try {
      chats = await _service.fetchChats();
      error = null;
    } catch (_) {
      error = 'Can’t reach the server. Showing what we have.';
    }
    loading = false;
    if (!_disposed) notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _scheduleRefresh(markDelivered: true);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    if (_channel != null) _service.client.removeChannel(_channel!);
    super.dispose();
  }
}
