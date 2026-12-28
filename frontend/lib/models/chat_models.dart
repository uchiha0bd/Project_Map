import 'package:cloud_firestore/cloud_firestore.dart';

enum ChatMessageType { text, alert, sos }

DateTime? _asDate(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is String) return DateTime.tryParse(value);
  return null;
}

/// One message inside a conversation (a normal text, or an overdue-student alert).
class ChatMessage {
  final String id;
  final String senderUid;
  final String senderName;
  final String senderRole; // 'chief' or 'invigilator'
  final String text;
  final ChatMessageType type;
  final DateTime createdAt;

  /// True while the message is only stored on this phone (not yet synced).
  final bool pending;

  // Only used by alert messages.
  final String? tripId;
  final String? matric;
  final String? hallName;
  final DateTime? departedAt;
  final int elapsedSeconds;
  final int limitSeconds;

  const ChatMessage({
    required this.id,
    required this.senderUid,
    required this.senderName,
    required this.senderRole,
    required this.text,
    required this.type,
    required this.createdAt,
    this.pending = false,
    this.tripId,
    this.matric,
    this.hallName,
    this.departedAt,
    this.elapsedSeconds = 0,
    this.limitSeconds = 0,
  });

  bool get isAlert => type == ChatMessageType.alert;
  bool get isSOS => type == ChatMessageType.sos;

  factory ChatMessage.fromMap(
    String id,
    Map<String, dynamic> data, {
    bool pending = false,
  }) {
    return ChatMessage(
      id: id,
      senderUid: data['senderUid'] as String? ?? '',
      senderName: data['senderName'] as String? ?? 'Unknown',
      senderRole: data['senderRole'] as String? ?? 'invigilator',
      text: data['text'] as String? ?? '',
      type: data['type'] == 'alert'
          ? ChatMessageType.alert
          : data['type'] == 'sos'
          ? ChatMessageType.sos
          : ChatMessageType.text,
      // The server timestamp is null for a moment on the sending phone.
      createdAt: _asDate(data['createdAt']) ?? DateTime.now(),
      pending: pending,
      tripId: data['tripId'] as String?,
      matric: data['matric'] as String?,
      hallName: data['hallName'] as String?,
      departedAt: _asDate(data['departedAt']),
      elapsedSeconds: (data['elapsedSeconds'] as num?)?.toInt() ?? 0,
      limitSeconds: (data['limitSeconds'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One conversation = one invigilator <-> the chief supervisors.
/// The conversation id is the invigilator's user id.
class ChatThread {
  final String chatId;
  final String invigilatorName;
  final String hallId;
  final String lastMessage;
  final DateTime? lastMessageAt;
  final String lastSenderRole;
  final int unreadForChief;
  final int unreadForInvigilator;

  /// True from the moment the chief sends an overdue alert until the
  /// invigilator replies (acknowledges it).
  final bool hasActiveAlert;

  const ChatThread({
    required this.chatId,
    required this.invigilatorName,
    required this.hallId,
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastSenderRole = '',
    this.unreadForChief = 0,
    this.unreadForInvigilator = 0,
    this.hasActiveAlert = false,
  });

  /// A conversation that has no messages yet.
  factory ChatThread.empty({
    required String chatId,
    required String invigilatorName,
    required String hallId,
  }) {
    return ChatThread(
      chatId: chatId,
      invigilatorName: invigilatorName,
      hallId: hallId,
    );
  }

  bool get hasMessages => lastMessageAt != null || lastMessage.isNotEmpty;

  int unreadFor(String role) =>
      role == 'chief' ? unreadForChief : unreadForInvigilator;

  ChatThread copyWith({String? invigilatorName, String? hallId}) {
    return ChatThread(
      chatId: chatId,
      invigilatorName: invigilatorName ?? this.invigilatorName,
      hallId: hallId ?? this.hallId,
      lastMessage: lastMessage,
      lastMessageAt: lastMessageAt,
      lastSenderRole: lastSenderRole,
      unreadForChief: unreadForChief,
      unreadForInvigilator: unreadForInvigilator,
      hasActiveAlert: hasActiveAlert,
    );
  }

  factory ChatThread.fromMap(String id, Map<String, dynamic> data) {
    return ChatThread(
      chatId: id,
      invigilatorName: data['invigilatorName'] as String? ?? 'Invigilator',
      hallId: data['hallId'] as String? ?? '',
      lastMessage: data['lastMessage'] as String? ?? '',
      lastMessageAt: _asDate(data['lastMessageAt']),
      lastSenderRole: data['lastSenderRole'] as String? ?? '',
      unreadForChief: (data['unreadForChief'] as num?)?.toInt() ?? 0,
      unreadForInvigilator:
          (data['unreadForInvigilator'] as num?)?.toInt() ?? 0,
      hasActiveAlert: data['hasActiveAlert'] as bool? ?? false,
    );
  }
}
