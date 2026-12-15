import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/models.dart';
import '../services/chat_backend.dart';

/// Chat list + live updates. Refetches when the backend says the list may be
/// stale (new message, membership change, realtime reconnect) and when the app
/// returns to the foreground.
class ChatListController extends ChangeNotifier with WidgetsBindingObserver {
  ChatListController(this._backend) {
    WidgetsBinding.instance.addObserver(this);
    _sub = _backend.watchChats(() => _scheduleRefresh(markDelivered: true));
    refresh();
  }

  final ChatBackend _backend;
  Subscription? _sub;
  Timer? _debounce;
  bool _disposed = false;

  List<ChatSummary> chats = const [];
  bool loading = true;
  String? error;
  String query = '';

  int get totalUnread => chats.fold(0, (s, c) => s + c.unread);

  List<ChatSummary> get visible {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return chats;
    return chats
        .where(
          (c) =>
              c.otherName.toLowerCase().contains(q) ||
              (c.lastBody ?? '').toLowerCase().contains(q),
        )
        .toList();
  }

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void _scheduleRefresh({bool markDelivered = false}) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      if (markDelivered) {
        try {
          await _backend.markDelivered();
        } catch (_) {}
      }
      await refresh();
    });
  }

  Future<void> refresh() async {
    try {
      chats = await _backend.fetchChats();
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
    _sub?.cancel();
    super.dispose();
  }
}
