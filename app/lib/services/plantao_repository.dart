import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/plantao.dart';

class PlantaoRepository {
  PlantaoRepository({this._firestore, this._auth});

  final FirebaseFirestore? _firestore;
  final FirebaseAuth? _auth;
  static const _localKey = 'plantao_records';

  Future<List<Plantao>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final local = prefs
            .getStringList(_localKey)
            ?.map((item) =>
                Plantao.fromMap(jsonDecode(item) as Map<String, dynamic>))
            .toList() ??
        <Plantao>[];

    final user = _auth?.currentUser;
    if (user == null || _firestore == null) return local;

    try {
      final snapshot = await _firestore
          .collection('usuarios')
          .doc(user.uid)
          .collection('plantao')
          .orderBy('date', descending: true)
          .get(const GetOptions(source: Source.cache));
      if (snapshot.docs.isNotEmpty) {
        final remote = snapshot.docs
            .map((doc) => Plantao.fromMap(doc.data()))
            .toList();
        await _saveLocal(remote);
        return remote;
      }
    } on FirebaseException {
      // The local cache remains available while offline.
    }
    return local;
  }

  Future<void> save(Plantao plantao) async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList(_localKey) ?? <String>[];
    items.removeWhere((item) =>
        (jsonDecode(item) as Map<String, dynamic>)['id'] == plantao.id);
    items.add(jsonEncode(plantao.toMap()));
    await prefs.setStringList(_localKey, items);

    final user = _auth?.currentUser;
    if (user != null && _firestore != null) {
      try {
        await _firestore
            .collection('usuarios')
            .doc(user.uid)
            .collection('plantao')
            .doc(plantao.id)
            .set(plantao.toMap());
      } on FirebaseException {
        // The record stays local until network synchronization is allowed.
      }
    }
  }

  Future<void> delete(String id) async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList(_localKey) ?? <String>[];
    items.removeWhere((item) =>
        (jsonDecode(item) as Map<String, dynamic>)['id'] == id);
    await prefs.setStringList(_localKey, items);

    final user = _auth?.currentUser;
    if (user != null && _firestore != null) {
      await _firestore
          .collection('usuarios')
          .doc(user.uid)
          .collection('plantao')
          .doc(id)
          .delete();
    }
  }

  Future<void> _saveLocal(List<Plantao> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _localKey,
      items.map((item) => jsonEncode(item.toMap())).toList(),
    );
  }
}
