import 'package:cloud_firestore/cloud_firestore.dart';

/// Fonte de dados remota (nuvem) de um usuário.
abstract class RemoteDataSource {
  Future<void> upsert(String colecao, String id, Map<String, dynamic> dados);
  Future<List<Map<String, dynamic>>> buscarTodos(String colecao);
}

/// Implementação Cloud Firestore.
///
/// Estrutura: `users/{uid}/contratos/{contratoId}` e
/// `users/{uid}/plantoes/{plantaoId}` (cada plantão guarda `contratoId`).
/// Exclusões são lógicas (`deleted: true`) para propagar entre aparelhos.
class FirestoreRemoteDataSource implements RemoteDataSource {
  FirestoreRemoteDataSource(this._db, this._uid);

  final FirebaseFirestore _db;
  final String _uid;

  static const _timeout = Duration(seconds: 20);

  CollectionReference<Map<String, dynamic>> _col(String colecao) =>
      _db.collection('users').doc(_uid).collection(colecao);

  @override
  Future<void> upsert(String colecao, String id, Map<String, dynamic> dados) {
    return _col(colecao)
        .doc(id)
        .set({...dados, 'syncedAt': FieldValue.serverTimestamp()})
        .timeout(_timeout);
  }

  @override
  Future<List<Map<String, dynamic>>> buscarTodos(String colecao) async {
    final snap = await _col(colecao)
        .get(const GetOptions(source: Source.server))
        .timeout(_timeout);
    return snap.docs.map((d) {
      final data = Map<String, dynamic>.from(d.data())..remove('syncedAt');
      data['id'] ??= d.id;
      return data;
    }).toList();
  }
}
