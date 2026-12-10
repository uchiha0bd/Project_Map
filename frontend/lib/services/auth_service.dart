import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/user_model.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  User? get currentUser => _auth.currentUser;

  Future<User> signIn(String email, String password) async {
    final result = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final firebaseUser = result.user;

    if (firebaseUser == null) {
      throw Exception('Login failed. No authenticated user was returned.');
    }

    return firebaseUser;
  }

  Future<UserModel> register({
    required String fullName,
    required String staffId,
    required String email,
    required String password,
    required String role,
  }) async {
    final normalizedRole = role.toLowerCase();

    if (normalizedRole != 'chief' && normalizedRole != 'invigilator') {
      throw Exception('Invalid account role.');
    }

    final credential = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    final firebaseUser = credential.user;

    if (firebaseUser == null) {
      throw Exception('Registration failed. No user account was created.');
    }

    final newUser = UserModel(
      uid: firebaseUser.uid,
      email: email.trim(),
      fullName: fullName.trim(),
      staffId: staffId.trim(),
      role: normalizedRole,
    );

    await _firestore
        .collection('users')
        .doc(firebaseUser.uid)
        .set(newUser.toMap());

    return newUser;
  }

  Future<void> syncStaffDirectory(UserModel user) async {
    await _firestore.collection('staff_directory').doc(user.uid).set({
      'fullName': user.fullName,
      'staffId': user.staffId,
      'role': user.role,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;

    if (user == null) {
      throw Exception('No authenticated user found.');
    }

    await user.sendEmailVerification();
  }

  Future<bool> reloadEmailVerification() async {
    var user = _auth.currentUser;

    if (user == null) return false;

    await user.reload();

    user = _auth.currentUser;

    if (user == null || !user.emailVerified) return false;

    await user.getIdToken(true);

    return true;
  }

  Future<UserModel?> getUserProfile(String uid) async {
    final doc = await _firestore.collection('users').doc(uid).get();

    if (!doc.exists || doc.data() == null) return null;

    return UserModel.fromMap(doc.data()!, uid);
  }

  Future<UserModel> updateUserProfile(
    UserModel user, {
    required String fullName,
    required String staffId,
  }) async {
    final updated = user.copyWith(
      fullName: fullName.trim(),
      staffId: staffId.trim(),
    );

    await _firestore.collection('users').doc(user.uid).update({
      'fullName': updated.fullName,
      'staffId': updated.staffId,
    });

    return updated;
  }

  Future<void> signOut() async {
    await _auth.signOut();
  }

  Future<bool> resetPassword(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
    return true;
  }
}
