import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/models.dart';

/// Thin wrapper over the Supabase calls the app needs. No state lives here.
class ChatService {
  ChatService(this.client);
  final SupabaseClient client;

  String get myId => client.auth.currentUser!.id;

  Future<List<ChatSummary>> fetchChats() async {
    final rows = await client.rpc('my_chats') as List;
    return rows
        .map((r) => ChatSummary.fromMap(r as Map<String, dynamic>))
        .toList();
  }

  Future<List<Profile>> searchProfiles(String query) async {
    var q = client.from('profiles').select().neq('id', myId);
    final term = query.trim().replaceAll(RegExp(r'[%_,()]'), '');
    if (term.isNotEmpty) q = q.ilike('display_name', '%$term%');
    final rows = await q.order('created_at', ascending: false).limit(30);
    return rows.map(Profile.fromMap).toList();
  }

  Future<Profile> fetchProfile(String id) async => Profile.fromMap(
    await client.from('profiles').select().eq('id', id).single(),
  );

  Future<String> startChat(String otherId) async =>
      (await client.rpc('start_chat', params: {'other': otherId})) as String;

  /// Newest [limit] messages, returned oldest-first.
  Future<List<Message>> fetchMessages(
    String conversationId, {
    int limit = 100,
  }) async {
    final rows = await client
        .from('messages')
        .select()
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(Message.fromMap).toList().reversed.toList();
  }

  /// Receipts written by [userId] (the other member) for the given messages.
  Future<Map<String, ReceiptStatus>> fetchReceipts(
    List<String> messageIds,
    String userId,
  ) async {
    if (messageIds.isEmpty) return {};
    final rows = await client
        .from('receipts')
        .select('message_id,status')
        .eq('user_id', userId)
        .inFilter('message_id', messageIds);
    return {
      for (final r in rows)
        r['message_id'] as String: r['status'] == 'read'
            ? ReceiptStatus.read
            : ReceiptStatus.delivered,
    };
  }

  Future<void> sendMessage(Message m) => client.from('messages').insert({
    'id': m.id,
    'conversation_id': m.conversationId,
    'sender_id': m.senderId,
    'body': m.body,
  });

  Future<void> markDelivered([String? conversationId]) =>
      client.rpc('mark_delivered', params: {'conv': conversationId});

  Future<void> markRead(String conversationId) =>
      client.rpc('mark_read', params: {'conv': conversationId});
}
