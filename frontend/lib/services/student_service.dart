import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/student_model.dart';

class StudentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// REAL CLOUD QUERY: Looks up a student purely from Cloud Firestore
  /// by QR token (case-tolerant) or by matric number. Zero hardcoded data.
  Future<StudentModel?> getStudentByMatric(String rawInput) async {
    final cleaned = rawInput.trim();
    if (cleaned.isEmpty) return null;

    final upper = cleaned.toUpperCase();

    try {
      // 1. Check exact QR token match (e.g. mixed-case Base64)
      var qrQuery = await _firestore
          .collection('students')
          .where('qrToken', isEqualTo: cleaned)
          .limit(1)
          .get();

      // 2. Fallback: check uppercase QR token match in case stored uppercased in Firestore
      if (qrQuery.docs.isEmpty && upper != cleaned) {
        qrQuery = await _firestore
            .collection('students')
            .where('qrToken', isEqualTo: upper)
            .limit(1)
            .get();
      }

      if (qrQuery.docs.isNotEmpty) {
        final doc = qrQuery.docs.first;
        return StudentModel.fromMap(doc.data(), doc.id);
      }

      // 3. Otherwise, query Firestore directly by Matric Number (Document ID)
      final doc = await _firestore.collection('students').doc(upper).get();
      if (doc.exists && doc.data() != null) {
        return StudentModel.fromMap(doc.data()!, doc.id);
      }
    } catch (e) {
      debugPrint('Firestore Student Query Error: $e');
    }

    return null;
  }
}
