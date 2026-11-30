import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/user_profile.dart';

class UserProfileRepository {
  const UserProfileRepository(this._firestore);

  final FirebaseFirestore _firestore;

  Future<UserProfile> loadOrCreate(User user) async {
    final reference = _firestore.collection('usuarios').doc(user.uid);
    var snapshot = await reference.get();
    if (!snapshot.exists) {
      await reference.set({
        'uid': user.uid,
        'nome': user.displayName ?? '',
        'email': user.email ?? '',
        'role': 'pessoal',
        'status': 'pending',
        'employeeId': null,
        'createdAt': FieldValue.serverTimestamp(),
      });
      snapshot = await reference.get();
    }

    final data = snapshot.data();
    if (data == null) {
      throw StateError('O perfil do usuário não foi encontrado no Firestore.');
    }
    return UserProfile.fromMap(user.uid, data);
  }

  Future<List<UserProfile>> loadAll() async {
    final snapshot = await _firestore.collection('usuarios').get();
    return snapshot.docs
        .map((document) => UserProfile.fromMap(document.id, document.data()))
        .toList();
  }

  Future<void> updateAccess({
    required String uid,
    required String role,
    required String status,
    required String? employeeId,
  }) {
    return _firestore.collection('usuarios').doc(uid).update({
      'role': role,
      'status': status,
      'employeeId': employeeId,
    });
  }
}
