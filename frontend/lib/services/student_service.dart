import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/student_model.dart';

class StudentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// REAL CLOUD QUERY: Looks up a student purely from Cloud Firestore
  /// by encrypted QR token or by matric number. Zero hardcoded data.
  Future<StudentModel?> getStudentByMatric(String rawInput) async {
    final cleaned = rawInput.trim();
    if (cleaned.isEmpty) return null;

    final upper = cleaned.toUpperCase();

    try {
      // 1. Check if the scanned QR payload matches any student's qrToken in Firestore
      final qrQuery = await _firestore
          .collection('students')
          .where('qrToken', isEqualTo: cleaned)
          .limit(1)
          .get();

      if (qrQuery.docs.isNotEmpty) {
        final doc = qrQuery.docs.first;
        return StudentModel.fromMap(doc.data(), doc.id);
      }

      // 2. Otherwise, query Firestore directly by Matric Number (Document ID)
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
