import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/student_model.dart';

class StudentService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// REAL CLOUD QUERY: Looks up a student by matric number from Firestore
  Future<StudentModel?> getStudentByMatric(String rawMatric) async {
    final matric = rawMatric.trim().toUpperCase();

    try {
      final doc = await _firestore.collection('students').doc(matric).get();

      if (doc.exists && doc.data() != null) {
        return StudentModel.fromMap(doc.data()!, doc.id);
      }
    } catch (e) {
      debugPrint('Firestore Student Query Error: $e');
    }

    return null; // Student not found
  }

  /// ONE-TIME AUTO SEEDER: Pushes the 35 mock students to Cloud Firestore
  Future<void> seedMockStudentsIfEmpty() async {
    try {
      final existing = await _firestore.collection('students').limit(1).get();

      // If database already has students, do not duplicate
      if (existing.docs.isNotEmpty) {
        debugPrint('Firestore students collection already populated.');
        return;
      }

      debugPrint('Seeding 35 mock students to Cloud Firestore...');
      final batch = _firestore.batch();

      final List<Map<String, String>> initialStudents = [
        {"matric": "B23CS1001", "name": "Ahmad Faiz", "gender": "Male"},
        {"matric": "B23CS1002", "name": "Nur Aisyah", "gender": "Female"},
        {"matric": "B23CS1003", "name": "Tan Wei Ming", "gender": "Male"},
        {"matric": "B23CS1004", "name": "Siti Sarah", "gender": "Female"},
        {"matric": "B23CS1005", "name": "Muhammad Haziq", "gender": "Male"},
        {"matric": "B23CS1006", "name": "Farah Nabilah", "gender": "Female"},
        {"matric": "B23CS1007", "name": "Chong Kah Weng", "gender": "Male"},
        {"matric": "B23CS1008", "name": "Divya Lakshmi", "gender": "Female"},
        {"matric": "B23CS1009", "name": "Haris Danial", "gender": "Male"},
        {"matric": "B23CS1010", "name": "Nurul Iman", "gender": "Female"},
        {"matric": "B23CS1011", "name": "Lim Jia Hui", "gender": "Female"},
        {"matric": "B23CS1012", "name": "Irfan Zikri", "gender": "Male"},
        {"matric": "B23CS1013", "name": "Anis Sofia", "gender": "Female"},
        {"matric": "B23CS1014", "name": "Kavitha Raj", "gender": "Female"},
        {"matric": "B23CS1015", "name": "Adam Harith", "gender": "Male"},
        {"matric": "B23CS1016", "name": "Natasha binti Ali", "gender": "Female"},
        {"matric": "B23CS1017", "name": "Lee Jun Jie", "gender": "Male"},
        {"matric": "B23CS1018", "name": "Nurul Izzah", "gender": "Female"},
        {"matric": "B23CS1019", "name": "Daniel Hakim", "gender": "Male"},
        {"matric": "B23CS1020", "name": "Wan Alya", "gender": "Female"},
        {"matric": "B23CS1021", "name": "Goh Yong Seng", "gender": "Male"},
        {"matric": "B23CS1022", "name": "Syazwan Asyraf", "gender": "Male"},
        {"matric": "B23CS1023", "name": "Nur Batrisyia", "gender": "Female"},
        {"matric": "B23CS1024", "name": "Raveen Kumar", "gender": "Male"},
        {"matric": "B23CS1025", "name": "Nur Syamimi", "gender": "Female"},
        {"matric": "B23CS1026", "name": "Afiq Danish", "gender": "Male"},
        {"matric": "B23CS1027", "name": "Teo Zhi Xuan", "gender": "Female"},
        {"matric": "B23CS1028", "name": "Zulhilmi bin Razak", "gender": "Male"},
        {"matric": "B23CS1029", "name": "Fatin Hamimah", "gender": "Female"},
        {"matric": "B23CS1030", "name": "Pravin Nair", "gender": "Male"},
        {"matric": "B23CS1031", "name": "Amirul Haziq", "gender": "Male"},
        {"matric": "B23CS1032", "name": "Sharifah Nadia", "gender": "Female"},
        {"matric": "B23CS1033", "name": "Heng Kai Lun", "gender": "Male"},
        {"matric": "B23CS1034", "name": "Zalikha Zulkifli", "gender": "Female"},
        {"matric": "B23CS1035", "name": "Mahmood Talib Jr", "gender": "Male"},
      ];

      for (final student in initialStudents) {
        final docRef = _firestore.collection('students').doc(student['matric']);
        batch.set(docRef, {
          'matricNumber': student['matric'],
          'fullName': student['name'],
          'gender': student['gender'],
          'faculty': 'Faculty of Computing',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
      debugPrint('Successfully seeded 35 students to Cloud Firestore!');
    } catch (e) {
      debugPrint('Error seeding students: $e');
    }
  }
}