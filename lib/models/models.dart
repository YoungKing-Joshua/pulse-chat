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
class ChatSummary {
  ChatSummary({
    required this.conversationId,
    required this.otherId,
    required this.otherName,
    required this.otherIsGuest,
    required this.lastBody,
    required this.lastAt,
    required this.lastSender,
    required this.unread,
  });

  final String conversationId;
  final String otherId;
  final String otherName;
  final bool otherIsGuest;
  final String? lastBody;
  final DateTime lastAt;
  final String? lastSender;
  final int unread;

  factory ChatSummary.fromMap(Map<String, dynamic> m) => ChatSummary(
        conversationId: m['conversation_id'] as String,
        otherId: m['other_id'] as String,
        otherName: m['other_name'] as String,
        otherIsGuest: m['other_is_guest'] as bool? ?? false,
        lastBody: m['last_body'] as String?,
        lastAt: DateTime.parse(m['last_at'] as String).toLocal(),
        lastSender: m['last_sender'] as String?,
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
