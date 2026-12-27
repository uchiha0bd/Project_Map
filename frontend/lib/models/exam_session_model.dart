import 'package:cloud_firestore/cloud_firestore.dart';

enum ExamSessionStatus { scheduled, ongoing, completed }

class ExamSessionModel {
  final String id;
  final String hallId;
  final String subject;
  final String chiefUid;
  final List<String> invigilatorUids;
  final DateTime startAt;
  final DateTime endAt;
  final DateTime? createdAt;
  final int allowedTripMinutes;

  const ExamSessionModel({
    required this.id,
    required this.hallId,
    required this.subject,
    required this.chiefUid,
    required this.invigilatorUids,
    required this.startAt,
    required this.endAt,
    this.createdAt,
    this.allowedTripMinutes = 10,
  });

  ExamSessionStatus get status {
    final now = DateTime.now();

    if (now.isBefore(startAt)) {
      return ExamSessionStatus.scheduled;
    }

    if (now.isBefore(endAt)) {
      return ExamSessionStatus.ongoing;
    }

    return ExamSessionStatus.completed;
  }

  bool get isDurationLocked => !DateTime.now().isBefore(startAt);

  factory ExamSessionModel.fromMap(Map<String, dynamic> data, String id) {
    return ExamSessionModel(
      id: id,
      hallId: data['hallId'] ?? '',
      subject: data['subject'] ?? '',
      chiefUid: data['chiefUid'] ?? '',
      invigilatorUids: List<String>.from(data['invigilatorUids'] ?? []),
      startAt: (data['startAt'] as Timestamp).toDate(),
      endAt: (data['endAt'] as Timestamp).toDate(),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
      allowedTripMinutes: (data['allowedTripMinutes'] as num?)?.toInt() ?? 10,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'hallId': hallId,
      'subject': subject,
      'chiefUid': chiefUid,
      'invigilatorUids': invigilatorUids,
      'startAt': Timestamp.fromDate(startAt),
      'endAt': Timestamp.fromDate(endAt),
      'allowedTripMinutes': allowedTripMinutes,
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
