import 'package:flutter/foundation.dart';

import '../models/models.dart';

/// Cancels a realtime subscription.
abstract class Subscription {
  void cancel();
}

/// Callbacks for one open conversation. All are optional-safe to call from
/// any isolate-local context; the backend calls them on the UI thread.
class LiveHandlers {
  LiveHandlers({
    required this.onMessage,
    required this.onReceipt,
    required this.onTyping,
    required this.onPresence,
    required this.onConnected,
  });

  /// A message was inserted (including echoes of our own sends).
  final void Function(Message message) onMessage;

  /// The other member's receipt for one of our messages changed.
  final void Function(String messageId, ReceiptStatus status) onReceipt;

  /// The other member is typing.
  final VoidCallback onTyping;

  /// The other member went online / offline.
  final void Function(bool online) onPresence;

  /// The realtime connection (re)established → caller should catch up.
  final VoidCallback onConnected;
}

abstract class LiveConversation {
  void sendTyping();
  void close();
}

/// Everything the UI needs from a backend. Implemented by Supabase and by the
/// in-memory demo backend, so screens and controllers never know which is live.
abstract class ChatBackend {
  bool get isDemo;
  String get myId;

  Future<List<ChatSummary>> fetchChats();
  Future<List<Profile>> searchProfiles(String query);
  Future<String> startChat(String otherId);

  /// The signed-in user's own profile, and renaming it (1–40 characters).
  Future<Profile> fetchMyProfile();
  Future<void> updateDisplayName(String name);

  /// Up to [limit] messages, oldest-first. With [before], only messages
  /// strictly older than that instant (for history paging).
  Future<List<Message>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  });

  /// Receipts written by [userId] (the other member) for the given messages.
  Future<Map<String, ReceiptStatus>> fetchReceipts(
    List<String> messageIds,
    String userId,
  );

  Future<void> sendMessage(Message m);
  Future<void> markDelivered([String? conversationId]);
  Future<void> markRead(String conversationId);

  /// Fires [onChange] when the chat list may be stale: a message arrived, a
  /// membership changed, or the realtime connection (re)subscribed.
  Subscription watchChats(VoidCallback onChange);

  LiveConversation openConversation(
    String conversationId,
    String otherId,
    LiveHandlers handlers,
  );
}

/// Sign-in surface, so the UI works the same with or without Supabase.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
}

abstract class AuthGateway {
  Stream<void> get changes;
  bool get signedIn;
  bool get isGuest;
  String? get email;

  Future<void> signInGuest();
  Future<void> signIn(String email, String password);
  Future<void> signUp(String name, String email, String password);
  Future<void> signOut();
}
