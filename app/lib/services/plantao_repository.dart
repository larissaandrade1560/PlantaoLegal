import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/plantao.dart';
import 'sync_queue_service.dart';

class PlantaoRepository {
  PlantaoRepository({
    this.firestore,
    this.auth,
    SyncQueueService? syncQueue,
    this.isWifiAvailable,
    this.enqueueWhenNoRemote = false,
  }) : _syncQueue = syncQueue ?? SyncQueueService.instance;

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final SyncQueueService _syncQueue;
  final bool Function()? isWifiAvailable;
  final bool enqueueWhenNoRemote;
  static const _localKey = 'plantao_records';
  static const _teamLocalKey = 'plantao_records_team_local';
  static const _archivedIdsKey = 'plantao_archived_ids_local';
  static const _localEditedIdsKey = 'plantao_edited_ids_local';

  bool get _canAttemptRemoteSync => isWifiAvailable?.call() ?? true;

  String get _userLocalKey =>
      '${_localKey}_${auth?.currentUser?.uid ?? 'demo'}';

  Future<List<Plantao>> load({
    required bool isRh,
    String? employeeId,
  }) async {
    final archivedIds = await _loadIdSet(_archivedIdsKey);
    final editedIds = await _loadIdSet(_localEditedIdsKey);
    final localItems = await _loadLocalRecords(
      isRh: isRh,
      employeeId: employeeId,
    );
    final remoteItems = <Plantao>[];

    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null && _canAttemptRemoteSync) {
      try {
        final collection = database
            .collection('hospitais')
            .doc('principal')
            .collection('plantoes');
        Query<Map<String, dynamic>> query = collection;
        if (!isRh) {
          final targetId = employeeId ?? user.uid;
          query = query
              .where('employeeId', isEqualTo: targetId)
              .where('deletedAt', isNull: true);
        }
        final snapshot = await query.orderBy('date', descending: true).get();
        remoteItems.addAll(
          snapshot.docs
              .map((document) => _plantaoFromFirestore(document.data()))
              .where(
                (plantao) =>
                    plantao.deletedAt == null &&
                    !archivedIds.contains(plantao.id),
              ),
        );
      } on FirebaseException {
        // Mantém funcionamento 100% offline/local quando Firestore não autorizar ou estiver sem rede.
      }
    }

    final merged = <String, Plantao>{};
    for (final item in localItems) {
      if (!archivedIds.contains(item.id)) {
        merged[item.id] = item;
      }
    }
    for (final item in remoteItems) {
      if (archivedIds.contains(item.id)) continue;
      if (editedIds.contains(item.id) && merged.containsKey(item.id)) {
        // Preserva edição local que ainda não foi aceita pelas regras do Firestore.
        continue;
      }
      merged[item.id] = item;
    }
    final result = merged.values
        .where((plantao) => plantao.deletedAt == null)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return result;
  }

  Future<void> save(Plantao plantao) async {
    await _saveLocalRecord(plantao);

    final editedIds = await _loadIdSet(_localEditedIdsKey);
    final database = firestore;
    final user = auth?.currentUser;
    final hasRemote = database != null && user != null;
    if (!hasRemote) {
      if (enqueueWhenNoRemote && !_canAttemptRemoteSync) {
        await _syncQueue.enqueue(
          entityType: SyncEntityType.plantao,
          operation: SyncOperationType.upsert,
          recordId: plantao.id,
          payload: plantao.toMap(),
        );
      }
      return;
    }
    if (plantao.employeeId == null) return;

    if (!_canAttemptRemoteSync) {
      if (editedIds.add(plantao.id)) {
        await _saveIdSet(_localEditedIdsKey, editedIds);
      }
      await _syncQueue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.upsert,
        recordId: plantao.id,
        payload: plantao.toMap(),
      );
      return;
    }

    try {
      await _writePlantaoToFirestore(
        database: database,
        uid: user.uid,
        plantao: plantao,
      );
      if (editedIds.remove(plantao.id)) {
        await _saveIdSet(_localEditedIdsKey, editedIds);
      }
      await _syncQueue.remove(SyncEntityType.plantao, plantao.id);
    } on FirebaseException {
      // Já foi salvo localmente (Offline-First); enfileira para reenvio resiliente.
      if (editedIds.add(plantao.id)) {
        await _saveIdSet(_localEditedIdsKey, editedIds);
      }
      await _syncQueue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.upsert,
        recordId: plantao.id,
        payload: plantao.toMap(),
      );
    }
  }

  Future<void> archive(String id) async {
    await _archiveLocalRecord(id);
    final editedIds = await _loadIdSet(_localEditedIdsKey);
    if (editedIds.remove(id)) {
      await _saveIdSet(_localEditedIdsKey, editedIds);
    }

    final database = firestore;
    final user = auth?.currentUser;
    final hasRemote = database != null && user != null;
    if (!hasRemote) {
      if (enqueueWhenNoRemote && !_canAttemptRemoteSync) {
        await _syncQueue.enqueue(
          entityType: SyncEntityType.plantao,
          operation: SyncOperationType.archive,
          recordId: id,
        );
      }
      return;
    }

    if (!_canAttemptRemoteSync) {
      await _syncQueue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.archive,
        recordId: id,
      );
      return;
    }

    try {
      await _archivePlantaoInFirestore(
        database: database,
        uid: user.uid,
        id: id,
      );
      await _syncQueue.remove(SyncEntityType.plantao, id);
    } on FirebaseException {
      // Já foi arquivado localmente; enfileira para reenvio ao reconectar.
      await _syncQueue.enqueue(
        entityType: SyncEntityType.plantao,
        operation: SyncOperationType.archive,
        recordId: id,
      );
    }
  }

  /// Executa um item pendente da fila resiliente de sincronização no Firestore.
  Future<void> executeQueuedItem(SyncQueueItem item) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database == null || user == null) {
      throw StateError('Firebase indisponível para sincronizar plantão.');
    }
    if (item.operation == SyncOperationType.upsert) {
      final payload = item.payload;
      if (payload == null) return;
      final plantao = Plantao.fromMap(payload);
      if (plantao.employeeId == null) return;
      await _writePlantaoToFirestore(
        database: database,
        uid: user.uid,
        plantao: plantao,
      );
      final editedIds = await _loadIdSet(_localEditedIdsKey);
      if (editedIds.remove(plantao.id)) {
        await _saveIdSet(_localEditedIdsKey, editedIds);
      }
    } else if (item.operation == SyncOperationType.archive ||
        item.operation == SyncOperationType.delete) {
      await _archivePlantaoInFirestore(
        database: database,
        uid: user.uid,
        id: item.recordId,
      );
    }
  }

  Future<void> _writePlantaoToFirestore({
    required FirebaseFirestore database,
    required String uid,
    required Plantao plantao,
  }) async {
    final data = plantao.toMap()
      ..['createdBy'] = uid
      ..['deletedAt'] = null
      ..['deletedBy'] = null;
    await database
        .collection('hospitais')
        .doc('principal')
        .collection('plantoes')
        .doc(plantao.id)
        .set(data);
  }

  Future<void> _archivePlantaoInFirestore({
    required FirebaseFirestore database,
    required String uid,
    required String id,
  }) async {
    await database
        .collection('hospitais')
        .doc('principal')
        .collection('plantoes')
        .doc(id)
        .update({
          'deletedAt': FieldValue.serverTimestamp(),
          'deletedBy': uid,
        });
  }

  Future<List<Plantao>> _loadLocalRecords({
    required bool isRh,
    String? employeeId,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final combined = <String, Plantao>{};

    void addRaw(List<String>? rawList) {
      if (rawList == null) return;
      for (final raw in rawList) {
        final record = Plantao.fromMap(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        if (record.deletedAt == null) {
          combined[record.id] = record;
        }
      }
    }

    addRaw(preferences.getStringList(_teamLocalKey));
    addRaw(preferences.getStringList(_userLocalKey));
    if (auth?.currentUser == null) {
      addRaw(preferences.getStringList(_localKey));
    }

    final all = combined.values.toList();
    if (isRh || employeeId == null) return all;
    return all.where((item) => item.employeeId == employeeId).toList();
  }

  Future<void> _saveLocalRecord(Plantao plantao) async {
    final preferences = await SharedPreferences.getInstance();
    for (final key in [_userLocalKey, _teamLocalKey]) {
      final items = List<String>.from(
        preferences.getStringList(key) ?? const [],
      );
      items.removeWhere(
        (item) =>
            (jsonDecode(item) as Map<String, dynamic>)['id'] == plantao.id,
      );
      items.add(jsonEncode(plantao.toMap()));
      await preferences.setStringList(key, items);
    }
  }

  Future<Set<String>> _loadIdSet(String key) async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList(key) ?? const []).toSet();
  }

  Future<void> _saveIdSet(String key, Set<String> ids) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(key, ids.toList());
  }

  Future<void> _archiveLocalRecord(String id) async {
    final preferences = await SharedPreferences.getInstance();
    final archivedIds = (preferences.getStringList(_archivedIdsKey) ?? const [])
        .toSet()
      ..add(id);
    await preferences.setStringList(_archivedIdsKey, archivedIds.toList());

    final archivedAt = DateTime.now().toIso8601String();
    for (final key in [_userLocalKey, _teamLocalKey, _localKey]) {
      final items = preferences.getStringList(key);
      if (items == null) continue;
      final updated = items.map((item) {
        final map = jsonDecode(item) as Map<String, dynamic>;
        if (map['id'] == id) {
          map['deletedAt'] = archivedAt;
        }
        return jsonEncode(map);
      }).toList();
      await preferences.setStringList(key, updated);
    }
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
