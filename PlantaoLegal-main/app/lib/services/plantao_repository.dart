import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/plantao.dart';

class PlantaoRepository {
  PlantaoRepository({this.firestore, this.auth});

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  static const _localKey = 'plantao_records';

  String get _userLocalKey =>
      '${_localKey}_${auth?.currentUser?.uid ?? 'demo'}';

  Future<List<Plantao>> load({
    required bool isRh,
    String? employeeId,
  }) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      final collection = database
          .collection('hospitais')
          .doc('principal')
          .collection('plantoes');
      Query<Map<String, dynamic>> query = collection;
      if (!isRh) {
        if (employeeId == null) {
          throw StateError('O perfil pessoal ainda não está vinculado.');
        }
        query = query
            .where('employeeId', isEqualTo: employeeId)
            .where('deletedAt', isNull: true);
      }
      final snapshot = await query.orderBy('date', descending: true).get();
      return snapshot.docs
          .map((document) => _plantaoFromFirestore(document.data()))
          .where((plantao) => plantao.deletedAt == null)
          .toList();
    }

    final preferences = await SharedPreferences.getInstance();
    final local = preferences.getStringList(_userLocalKey) ??
        (user == null ? preferences.getStringList(_localKey) : null);
    return local
            ?.map((item) =>
                Plantao.fromMap(jsonDecode(item) as Map<String, dynamic>))
            .where((plantao) => plantao.deletedAt == null)
            .toList() ??
        <Plantao>[];
  }

  Future<void> save(Plantao plantao) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      if (plantao.employeeId == null) {
        throw StateError('O plantão precisa estar vinculado a um funcionário.');
      }
      final data = plantao.toMap()
        ..['createdBy'] = user.uid
        ..['deletedAt'] = null
        ..['deletedBy'] = null;
      await database
          .collection('hospitais')
          .doc('principal')
          .collection('plantoes')
          .doc(plantao.id)
          .set(data);
      return;
    }

    final preferences = await SharedPreferences.getInstance();
    final items = preferences.getStringList(_userLocalKey) ?? <String>[];
    items.removeWhere(
      (item) => (jsonDecode(item) as Map<String, dynamic>)['id'] == plantao.id,
    );
    items.add(jsonEncode(plantao.toMap()));
    await preferences.setStringList(_userLocalKey, items);
  }

  Future<void> archive(String id) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      await database
          .collection('hospitais')
          .doc('principal')
          .collection('plantoes')
          .doc(id)
          .update({
            'deletedAt': FieldValue.serverTimestamp(),
            'deletedBy': user.uid,
          });
      return;
    }

    final preferences = await SharedPreferences.getInstance();
    final items = preferences.getStringList(_userLocalKey) ?? <String>[];
    final archivedAt = DateTime.now().toIso8601String();
    final updated = items.map((item) {
      final map = jsonDecode(item) as Map<String, dynamic>;
      if (map['id'] == id) {
        map['deletedAt'] = archivedAt;
      }
      return jsonEncode(map);
    }).toList();
    await preferences.setStringList(_userLocalKey, updated);
  }

  Plantao _plantaoFromFirestore(Map<String, dynamic> data) {
    final normalized = Map<String, dynamic>.from(data);
    final deletedAt = normalized['deletedAt'];
    if (deletedAt is Timestamp) {
      normalized['deletedAt'] = deletedAt.toDate().toIso8601String();
    }
    return Plantao.fromMap(normalized);
  }
}
