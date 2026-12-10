import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/exam_session_model.dart';

class ExamSessionService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _sessions =>
      _firestore.collection('exam_sessions');

  /// Watches exam sessions created by a particular Chief Supervisor.
  Stream<List<ExamSessionModel>> watchChiefSessions(String chiefUid) {
    return _sessions
        .where('chiefUid', isEqualTo: chiefUid)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => ExamSessionModel.fromMap(doc.data(), doc.id))
                  .toList()
                ..sort((a, b) => a.startAt.compareTo(b.startAt)),
        );
  }

  /// Watches exam sessions assigned to a particular invigilator.
  Stream<List<ExamSessionModel>> watchInvigilatorSessions(
    String invigilatorUid,
  ) {
    return _sessions
        .where('invigilatorUids', arrayContains: invigilatorUid)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs
                  .map((doc) => ExamSessionModel.fromMap(doc.data(), doc.id))
                  .toList()
                ..sort((a, b) => a.startAt.compareTo(b.startAt)),
        );
  }

  /// Creates an exam session and assigns its invigilators.
  ///
  /// The Chief UID is supplied from the authenticated account.
  Future<String> createSession({
    required String chiefUid,
    required String hallId,
    required String subject,
    required List<String> invigilatorUids,
    required DateTime startAt,
    required DateTime endAt,
  }) async {
    if (chiefUid.trim().isEmpty) {
      throw Exception('Chief account is required.');
    }

    if (hallId.trim().isEmpty) {
      throw Exception('Please select an exam hall.');
    }

    if (subject.trim().isEmpty) {
      throw Exception('Please enter the exam subject.');
    }

    if (invigilatorUids.isEmpty) {
      throw Exception('Please assign at least one invigilator.');
    }

    if (!endAt.isAfter(startAt)) {
      throw Exception('Exam end time must be after start time.');
    }

    final assignedUids = invigilatorUids.toSet().toList();

    // Only query sessions created by this Chief.
    // This is compatible with the current Firestore read rules.
    final existingSessions = await _sessions
        .where('chiefUid', isEqualTo: chiefUid)
        .get();

    for (final doc in existingSessions.docs) {
      final existing = ExamSessionModel.fromMap(doc.data(), doc.id);

      final sameSubject =
          existing.subject.trim().toLowerCase() == subject.trim().toLowerCase();

      final differentHall = existing.hallId != hallId;

      final sharesInvigilator = existing.invigilatorUids.any(
        (uid) => assignedUids.contains(uid),
      );

      final overlapping =
          startAt.isBefore(existing.endAt) && endAt.isAfter(existing.startAt);

      if (sameSubject && differentHall && sharesInvigilator && overlapping) {
        throw Exception(
          'An assigned invigilator already has an overlapping '
          'session for this subject at another hall.',
        );
      }
    }

    final sessionRef = _sessions.doc();

    final session = ExamSessionModel(
      id: sessionRef.id,
      hallId: hallId,
      subject: subject.trim(),
      chiefUid: chiefUid,
      invigilatorUids: assignedUids,
      startAt: startAt,
      endAt: endAt,
    );

    await sessionRef.set(session.toMap());

    return sessionRef.id;
  }
}
