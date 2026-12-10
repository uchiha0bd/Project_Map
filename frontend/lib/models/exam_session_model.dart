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

  const ExamSessionModel({
    required this.id,
    required this.hallId,
    required this.subject,
    required this.chiefUid,
    required this.invigilatorUids,
    required this.startAt,
    required this.endAt,
    this.createdAt,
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
      'createdAt': FieldValue.serverTimestamp(),
    };
  }
}
