import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/models/chat_models.dart';
import 'package:frontend/utils/chat_time.dart';

void main() {
  test('parses an overdue alert message', () {
    final m = ChatMessage.fromMap('m1', {
      'senderUid': 'chief1',
      'senderName': 'Chief',
      'senderRole': 'chief',
      'text': 'Please locate the student.',
      'type': 'alert',
      'createdAt': Timestamp.fromDate(DateTime(2026, 12, 9, 10, 20)),
      'tripId': 't1',
      'matric': 'B23CS1042',
      'hallName': 'Hall A',
      'departedAt': Timestamp.fromDate(DateTime(2026, 12, 9, 10, 14)),
      'elapsedSeconds': 395,
      'limitSeconds': 360,
    });
    expect(m.isAlert, true);
    expect(m.matric, 'B23CS1042');
    expect(m.elapsedSeconds, 395);
    expect(m.departedAt, DateTime(2026, 12, 9, 10, 14));
  });

  test('a message with a pending server timestamp still gets a time', () {
    final m = ChatMessage.fromMap('m2', {'text': 'hi', 'createdAt': null});
    expect(m.type, ChatMessageType.text);
    expect(m.createdAt, isNotNull);
  });

  test('thread unread counts are per role', () {
    final t = ChatThread.fromMap('u1', {
      'invigilatorName': 'Mahmood Talib',
      'hallId': 'hall_a',
      'unreadForChief': 2,
      'unreadForInvigilator': 0,
      'hasActiveAlert': true,
    });
    expect(t.unreadFor('chief'), 2);
    expect(t.unreadFor('invigilator'), 0);
    expect(t.hasActiveAlert, true);
    expect(ChatThread.empty(chatId: 'u2', invigilatorName: 'X', hallId: 'h').hasMessages, false);
  });

  test('time formatting', () {
    expect(formatClock(DateTime(2026, 12, 9, 0, 5)), '12:05 AM');
    expect(formatClock(DateTime(2026, 12, 9, 10, 20)), '10:20 AM');
    expect(formatClock(DateTime(2026, 12, 9, 13, 0)), '1:00 PM');
    final now = DateTime(2026, 12, 9, 12);
    expect(formatDayLabel(DateTime(2026, 12, 9, 8), now: now), 'Today · 9 Dec 2026');
    expect(formatListTime(DateTime(2026, 12, 8, 8), now: now), '8 Dec');
  });
}
