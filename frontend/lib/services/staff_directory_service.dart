import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_model.dart';

class StaffDirectoryService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _directory =>
      _firestore.collection('staff_directory');

  /// Publishes the verified user's limited staff profile.
  Future<void> syncStaffProfile(UserModel user) async {
    await _directory.doc(user.uid).set({
      'fullName': user.fullName,
      'staffId': user.staffId,
      'role': user.role,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Retrieves all registered invigilators for Chief selection.
  Stream<List<UserModel>> watchInvigilators() {
    return _directory
        .where('role', isEqualTo: 'invigilator')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs.map((doc) {
            final data = doc.data();

            return UserModel(
              uid: doc.id,
              email: '',
              fullName: data['fullName'] ?? '',
              staffId: data['staffId'] ?? '',
              role: data['role'] ?? 'invigilator',
            );
          }).toList(),
        );
  }
}
