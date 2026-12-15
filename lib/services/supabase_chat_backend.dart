import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';
import 'chat_backend.dart';

class _Sub implements Subscription {
  _Sub(this._onCancel);
  final VoidCallback _onCancel;
  @override
  void cancel() => _onCancel();
}

/// Real backend: Supabase Postgres + Realtime.
class SupabaseChatBackend implements ChatBackend {
  SupabaseChatBackend(this.client);
  final SupabaseClient client;

  @override
  bool get isDemo => false;

  @override
  String get myId => client.auth.currentUser!.id;

  @override
  Future<List<ChatSummary>> fetchChats() async {
    final rows = await client.rpc('my_chats') as List;
    return rows
        .map((r) => ChatSummary.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<Profile>> searchProfiles(String query) async {
    var q = client.from('profiles').select().neq('id', myId);
    final term = query.trim().replaceAll(RegExp(r'[%_,()]'), '');
    if (term.isNotEmpty) q = q.ilike('display_name', '%$term%');
    final rows = await q.order('created_at', ascending: false).limit(30);
    return rows.map(Profile.fromMap).toList();
  }

  @override
  Future<Profile> fetchMyProfile() async => Profile.fromMap(
    await client.from('profiles').select().eq('id', myId).single(),
  );

  @override
  Future<void> updateDisplayName(String name) async {
    await client
        .from('profiles')
        .update({'display_name': name.trim()})
        .eq('id', myId);
  }

  @override
  Future<String> startChat(String otherId) async =>
      (await client.rpc('start_chat', params: {'other': otherId})) as String;

  @override
  Future<String> createGroup(String title, List<String> memberIds) async =>
      (await client.rpc(
        'create_group',
        params: {'group_title': title, 'member_ids': memberIds},
      )) as String;

  @override
  Future<List<Profile>> fetchMembers(String conversationId) async {
    final rows = await client
        .from('members')
        .select('profiles(id,display_name,is_guest)')
        .eq('conversation_id', conversationId);
    return [
      for (final r in rows)
        if (r['profiles'] is Map)
          Profile.fromMap(Map<String, dynamic>.from(r['profiles'] as Map)),
    ];
  }

  @override
  Future<List<Message>> fetchMessages(
    String conversationId, {
    int limit = 50,
    DateTime? before,
  }) async {
    var q = client
        .from('messages')
        .select()
        .eq('conversation_id', conversationId);
    if (before != null) {
      q = q.lt('created_at', before.toUtc().toIso8601String());
    }
    final rows = await q.order('created_at', ascending: false).limit(limit);
    return rows.map(Message.fromMap).toList().reversed.toList();
  }

  @override
  Future<Map<String, Map<String, ReceiptStatus>>> fetchReceipts(
    List<String> messageIds,
  ) async {
    if (messageIds.isEmpty) return {};
    final rows = await client
        .from('receipts')
        .select('message_id,user_id,status')
        .inFilter('message_id', messageIds);
    final out = <String, Map<String, ReceiptStatus>>{};
    for (final r in rows) {
      (out[r['message_id'] as String] ??= {})[r['user_id'] as String] =
          r['status'] == 'read' ? ReceiptStatus.read : ReceiptStatus.delivered;
    }
    return out;
  }

  @override
  Future<void> sendMessage(Message m) => client.from('messages').insert({
    'id': m.id,
    'conversation_id': m.conversationId,
    'sender_id': m.senderId,
    'body': m.body,
  });

  @override
  Future<void> markDelivered([String? conversationId]) =>
      client.rpc('mark_delivered', params: {'conv': conversationId});

  @override
  Future<void> markRead(String conversationId) =>
      client.rpc('mark_read', params: {'conv': conversationId});

  @override
  Subscription watchChats(VoidCallback onChange) {
    final ch = client
        .channel('chat-list-$myId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'members',
          callback: (_) => onChange(),
        )
        .subscribe((status, _) {
          // Fires on first connect and on every reconnect → catches up missed messages.
          if (status == RealtimeSubscribeStatus.subscribed) onChange();
        });
    return _Sub(() => client.removeChannel(ch));
  }

  @override
  LiveConversation openConversation(String conversationId, LiveHandlers h) {
    final db = client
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
          callback: (p) => h.onMessage(Message.fromMap(p.newRecord)),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'receipts',
          callback: (p) {
            final r = p.newRecord;
            // Our own receipts (for others' messages) are not interesting here.
            if (r.isEmpty || r['user_id'] == myId) return;
            h.onReceipt(
              r['message_id'] as String,
              r['user_id'] as String,
              r['status'] == 'read'
                  ? ReceiptStatus.read
                  : ReceiptStatus.delivered,
            );
          },
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) h.onConnected();
        });

    // Broadcast (typing) + presence (online), keyed by user id.
    late final RealtimeChannel live;
    live =
        client.channel(
            'conv-live-$conversationId',
            opts: RealtimeChannelConfig(key: myId),
          )
          ..onBroadcast(
            event: 'typing',
            callback: (payload) {
              final inner = payload['payload'];
              final from = (inner is Map
                  ? inner['user_id']
                  : payload['user_id']);
              if (from is String && from != myId) h.onTyping(from);
            },
          )
          ..onPresenceSync(
            (_) => h.onPresence({
              for (final s in live.presenceState())
                if (s.key != myId) s.key,
            }),
          )
          ..subscribe((status, _) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              live.track({'at': DateTime.now().toIso8601String()});
            }
          });

    return _Live(
      onTyping: () => live.sendBroadcastMessage(
        event: 'typing',
        payload: {'user_id': myId},
      ),
      onClose: () {
        client.removeChannel(db);
        client.removeChannel(live);
      },
    );
  }
}

class _Live implements LiveConversation {
  _Live({required this.onTyping, required this.onClose});
  final VoidCallback onTyping;
  final VoidCallback onClose;
  @override
  void sendTyping() => onTyping();
  @override
  void close() => onClose();
}

class SupabaseAuthGateway implements AuthGateway {
  SupabaseAuthGateway(this._auth);
  final GoTrueClient _auth;

  @override
  Stream<void> get changes => _auth.onAuthStateChange.map((_) {});
  @override
  bool get signedIn => _auth.currentSession != null;
  @override
  bool get isGuest => _auth.currentUser?.isAnonymous ?? false;
  @override
  String? get email => _auth.currentUser?.email;

  Future<void> _wrap(Future<void> Function() f) async {
    try {
      await f();
    } on AuthException catch (e) {
      throw AuthFailure(e.message);
    }
  }

  @override
  Future<void> signInGuest() => _wrap(() => _auth.signInAnonymously());

  @override
  Future<void> signIn(String email, String password) => _wrap(
    () => _auth.signInWithPassword(email: email.trim(), password: password),
  );

  @override
  Future<void> signUp(String name, String email, String password) =>
      _wrap(() async {
        final res = await _auth.signUp(
          email: email.trim(),
          password: password,
          data: {'display_name': name.trim()},
        );
        if (res.session == null) {
          throw const AuthFailure(
            'Check your inbox to confirm your email, then sign in.',
          );
        }
      });

  @override
  Future<void> signOut() => _auth.signOut();
}
