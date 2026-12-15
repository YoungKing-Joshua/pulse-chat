enum ReceiptStatus { sending, failed, sent, delivered, read }

class Profile {
  Profile({required this.id, required this.name, required this.isGuest});
  final String id;
  final String name;
  final bool isGuest;

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
    id: m['id'] as String,
    name: m['display_name'] as String,
    isGuest: m['is_guest'] as bool? ?? false,
  );
}

/// One row of the chat list (from the `my_chats()` function).
///
/// For direct chats [title] is the partner's name and [otherId] their id; for
/// groups [title] is the group title and [otherId] is null.
class ChatSummary {
  ChatSummary({
    required this.conversationId,
    required this.title,
    this.isGroup = false,
    this.otherId,
    this.otherIsGuest = false,
    this.memberCount = 2,
    this.lastBody,
    required this.lastAt,
    this.lastSender,
    this.lastSenderName,
    this.unread = 0,
  });

  final String conversationId;
  final String title;
  final bool isGroup;
  final String? otherId;
  final bool otherIsGuest;
  final int memberCount;
  final String? lastBody;
  final DateTime lastAt;
  final String? lastSender;
  final String? lastSenderName;
  final int unread;

  factory ChatSummary.fromMap(Map<String, dynamic> m) => ChatSummary(
    conversationId: m['conversation_id'] as String,
    title: (m['title'] as String?) ?? 'Chat',
    isGroup: m['kind'] == 'group',
    otherId: m['other_id'] as String?,
    otherIsGuest: m['other_is_guest'] as bool? ?? false,
    memberCount: (m['member_count'] as num?)?.toInt() ?? 2,
    lastBody: m['last_body'] as String?,
    lastAt: DateTime.parse(m['last_at'] as String).toLocal(),
    lastSender: m['last_sender'] as String?,
    lastSenderName: m['last_sender_name'] as String?,
    unread: (m['unread'] as num?)?.toInt() ?? 0,
  );
}

class Message {
  Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.body,
    required this.createdAt,
    this.status = ReceiptStatus.sent,
  });

  final String id;
  final String conversationId;
  final String senderId;
  final String body;
  final DateTime createdAt;
  final ReceiptStatus status;

  Message copyWith({ReceiptStatus? status}) => Message(
    id: id,
    conversationId: conversationId,
    senderId: senderId,
    body: body,
    createdAt: createdAt,
    status: status ?? this.status,
  );

  factory Message.fromMap(Map<String, dynamic> m) => Message(
    id: m['id'] as String,
    conversationId: m['conversation_id'] as String,
    senderId: m['sender_id'] as String,
    body: m['body'] as String,
    createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
  );
}
