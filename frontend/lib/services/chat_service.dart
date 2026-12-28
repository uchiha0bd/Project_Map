import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/chat_models.dart';
import '../models/user_model.dart';

/// Firestore layout:
///   chats/{invigilatorUid}                  -> conversation summary (ChatThread)
///   chats/{invigilatorUid}/messages/{id}    -> messages (ChatMessage)
class ChatService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _chats =>
      _db.collection('chats');

  Stream<List<ChatThread>> watchAllThreads() {
    return _chats.snapshots().map(
      (snap) =>
          snap.docs.map((d) => ChatThread.fromMap(d.id, d.data())).toList(),
    );
  }

  Stream<ChatThread?> watchThread(String chatId) {
    return _chats.doc(chatId).snapshots().map((doc) {
      final data = doc.data();
      return data == null ? null : ChatThread.fromMap(doc.id, data);
    });
  }

  Stream<List<UserModel>> watchInvigilators() {
    return _db
        .collection('users')
        .where('role', isEqualTo: 'invigilator')
        .snapshots()
        .map(
          (snap) =>
              snap.docs.map((d) => UserModel.fromMap(d.data(), d.id)).toList(),
        );
  }

  Stream<List<ChatMessage>> watchMessages(String chatId) {
    return _chats
        .doc(chatId)
        .collection('messages')
        .orderBy('createdAt')
        .snapshots()
        .map(
          (snap) => snap.docs
              .map(
                (d) => ChatMessage.fromMap(
                  d.id,
                  d.data(),
                  pending: d.metadata.hasPendingWrites,
                ),
              )
              .toList(),
        );
  }

  /// Writes the message and updates the conversation summary in one batch.
  Future<void> send({
    required ChatThread thread,
    required UserModel sender,
    required String text,
    Map<String, dynamic>? alert,
    bool sos = false,
    String? preview,
  }) {
    final chatRef = _chats.doc(thread.chatId);
    final msgRef = chatRef.collection('messages').doc();
    final fromChief = sender.role == 'chief';
    final isAlert = alert != null;
    final isSOS = sos;

    final batch = _db.batch();
    batch.set(msgRef, {
      'senderUid': sender.uid,
      'senderName': sender.fullName,
      'senderRole': sender.role,
      'text': text,
      'type': isAlert
          ? 'alert'
          : isSOS
          ? 'sos'
          : 'text',
      'createdAt': FieldValue.serverTimestamp(),
      if (alert != null) ...alert,
    });
    batch.set(chatRef, {
      'invigilatorUid': thread.chatId,
      'invigilatorName': thread.invigilatorName,
      'hallId': thread.hallId,
      'lastMessage': preview ?? text,
      'lastMessageAt': FieldValue.serverTimestamp(),
      'lastSenderRole': sender.role,
      // Only the *other* side gets an unread message.
      if (fromChief)
        'unreadForInvigilator': FieldValue.increment(1)
      else
        'unreadForChief': FieldValue.increment(1),
      // An alert opens the "action required" state; the invigilator's reply closes it.
      if (isAlert) 'hasActiveAlert': true,
      if (!fromChief && !isSOS) 'hasActiveAlert': false,
    }, SetOptions(merge: true));
    return batch.commit();
  }

  Future<void> markRead(String chatId, String role) {
    final field = role == 'chief' ? 'unreadForChief' : 'unreadForInvigilator';
    return _chats.doc(chatId).update({field: 0});
  }
}
