import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/employee.dart';
import '../models/work_contract.dart';
import 'sync_queue_service.dart';

class ContractRepository {
  const ContractRepository({
    this.firestore,
    this.auth,
    this.syncQueue,
    this.isWifiAvailable,
    this.enqueueWhenNoRemote = false,
  });

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  final SyncQueueService? syncQueue;
  final bool Function()? isWifiAvailable;
  final bool enqueueWhenNoRemote;

  static const _storageKey = 'plantao_legal_work_contracts';
  static const _seededEmployeesKey = 'plantao_legal_contracts_seeded_employees';
  static const _deletedIdsKey = 'plantao_legal_deleted_contract_ids';

  SyncQueueService get _queue => syncQueue ?? SyncQueueService.instance;
  bool get _canAttemptRemoteSync => isWifiAvailable?.call() ?? true;

  Future<List<WorkContract>> _loadLocalAll() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];

    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((item) => WorkContract.fromMap(item as Map<String, dynamic>))
        .toList();
  }

  Future<Set<String>> _loadDeletedIds() async {
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getStringList(_deletedIdsKey) ?? const []).toSet();
  }

  Future<void> _saveDeletedIds(Set<String> ids) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setStringList(_deletedIdsKey, ids.toList());
  }

  Future<List<WorkContract>> loadAll({String? employeeId}) async {
    final localContracts = await _loadLocalAll();
    final deletedIds = await _loadDeletedIds();
    final pendingIds = await _queue.pendingRecordIds(SyncEntityType.contract);
    final merged = <String, WorkContract>{
      for (final contract in localContracts)
        if (!deletedIds.contains(contract.id)) contract.id: contract,
    };

    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null && _canAttemptRemoteSync) {
      try {
        Query<Map<String, dynamic>> query = database
            .collection('hospitais')
            .doc('principal')
            .collection('contratos');
        if (employeeId != null && employeeId.isNotEmpty) {
          query = query.where('employeeId', isEqualTo: employeeId);
        }
        final snapshot = await query.get();
        var updatedFromCloud = false;
        for (final doc in snapshot.docs) {
          if (deletedIds.contains(doc.id)) continue;
          if (pendingIds.contains(doc.id) && merged.containsKey(doc.id)) {
            // Preserva alteração local pendente na fila de sincronização.
            continue;
          }
          final remote = WorkContract.fromMap({
            ...doc.data(),
            'id': doc.id,
          });
          merged[remote.id] = remote;
          updatedFromCloud = true;
        }
        if (updatedFromCloud) {
          await saveAll(merged.values.toList());
        }
      } on FirebaseException {
        // Mantém funcionamento 100% offline-first local se Firestore não autorizar ou estiver sem rede.
      }
    }

    final contracts = merged.values.toList();
    if (employeeId == null) return contracts;
    return contracts
        .where((contract) => contract.employeeId == employeeId)
        .toList();
  }

  Future<void> saveAll(List<WorkContract> contracts) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(contracts.map((contract) => contract.toMap()).toList()),
    );
    if (!saved) {
      throw StateError('Não foi possível salvar os contratos localmente.');
    }
  }

  Future<List<WorkContract>> ensureDefaultContracts(
    List<Employee> employees,
  ) async {
    final preferences = await SharedPreferences.getInstance();
    final seeded = (preferences.getStringList(_seededEmployeesKey) ?? const [])
        .toSet();
    final existing = List<WorkContract>.from(await loadAll());
    var changed = false;
    var seededChanged = false;
    final newlyCreated = <WorkContract>[];

    for (final employee in employees) {
      final hasAny = existing.any(
        (contract) => contract.employeeId == employee.id,
      );
      if (!hasAny && !seeded.contains(employee.id)) {
        final created = WorkContract(
          id: 'default-${employee.id}',
          employeeId: employee.id,
          institution: employee.department.trim().isNotEmpty
              ? employee.department.trim()
              : 'Hospital Principal',
          role: employee.role.trim().isNotEmpty
              ? employee.role.trim()
              : 'Plantonista',
          dailyHours: employee.jornada.dailyHours,
          weeklyLimitHours: employee.jornada.weeklyHours,
          remuneration: employee.salary,
          active: employee.active,
        );
        existing.add(created);
        newlyCreated.add(created);
        changed = true;
      }
      if (seeded.add(employee.id)) {
        seededChanged = true;
      }
    }

    if (changed) {
      await saveAll(existing);
      for (final contract in newlyCreated) {
        await _syncUpsertRemoteOrQueue(contract);
      }
    }
    if (seededChanged) {
      await preferences.setStringList(_seededEmployeesKey, seeded.toList());
    }
    return existing;
  }

  Future<List<WorkContract>> upsert(WorkContract contract) async {
    final existing = List<WorkContract>.from(await _loadLocalAll());
    final index = existing.indexWhere((item) => item.id == contract.id);
    if (index == -1) {
      existing.insert(0, contract);
    } else {
      existing[index] = contract;
    }
    await saveAll(existing);
    final deletedIds = await _loadDeletedIds();
    if (deletedIds.remove(contract.id)) {
      await _saveDeletedIds(deletedIds);
    }
    await _syncUpsertRemoteOrQueue(contract);
    return existing;
  }

  Future<List<WorkContract>> setActive(String contractId, bool active) async {
    final existing = List<WorkContract>.from(await _loadLocalAll());
    WorkContract? updatedContract;
    final updated = existing.map((item) {
      if (item.id == contractId) {
        updatedContract = item.copyWith(active: active);
        return updatedContract!;
      }
      return item;
    }).toList();
    await saveAll(updated);
    if (updatedContract != null) {
      await _syncUpsertRemoteOrQueue(updatedContract!);
    }
    return updated;
  }

  Future<List<WorkContract>> delete(String contractId) async {
    final existing = List<WorkContract>.from(await _loadLocalAll());
    existing.removeWhere((item) => item.id == contractId);
    await saveAll(existing);
    final deletedIds = await _loadDeletedIds()..add(contractId);
    await _saveDeletedIds(deletedIds);
    await _syncDeleteRemoteOrQueue(contractId);
    return existing;
  }

  Future<List<WorkContract>> deleteByEmployee(String employeeId) async {
    final existing = List<WorkContract>.from(await _loadLocalAll());
    final toRemove = existing
        .where((item) => item.employeeId == employeeId)
        .map((item) => item.id)
        .toList();
    if (toRemove.isEmpty) return existing;
    existing.removeWhere((item) => item.employeeId == employeeId);
    await saveAll(existing);
    final deletedIds = await _loadDeletedIds()..addAll(toRemove);
    await _saveDeletedIds(deletedIds);
    for (final contractId in toRemove) {
      await _syncDeleteRemoteOrQueue(contractId);
    }
    return existing;
  }

  /// Executa um item pendente de contrato da fila resiliente no Firestore.
  Future<void> executeQueuedItem(SyncQueueItem item) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database == null || user == null) {
      throw StateError('Firebase indisponível para sincronizar contrato.');
    }
    final collection = database
        .collection('hospitais')
        .doc('principal')
        .collection('contratos');
    if (item.operation == SyncOperationType.upsert) {
      final payload = item.payload;
      if (payload == null) return;
      final contract = WorkContract.fromMap(payload);
      await collection.doc(contract.id).set({
        ...contract.toMap(),
        'updatedBy': user.uid,
      });
    } else if (item.operation == SyncOperationType.delete ||
        item.operation == SyncOperationType.archive) {
      await collection.doc(item.recordId).delete();
    }
  }

  Future<void> _syncUpsertRemoteOrQueue(WorkContract contract) async {
    final database = firestore;
    final user = auth?.currentUser;
    final hasRemote = database != null && user != null;
    if (!hasRemote) {
      if (enqueueWhenNoRemote && !_canAttemptRemoteSync) {
        await _queue.enqueue(
          entityType: SyncEntityType.contract,
          operation: SyncOperationType.upsert,
          recordId: contract.id,
          payload: contract.toMap(),
        );
      }
      return;
    }
    if (!_canAttemptRemoteSync) {
      await _queue.enqueue(
        entityType: SyncEntityType.contract,
        operation: SyncOperationType.upsert,
        recordId: contract.id,
        payload: contract.toMap(),
      );
      return;
    }
    try {
      await database
          .collection('hospitais')
          .doc('principal')
          .collection('contratos')
          .doc(contract.id)
          .set({...contract.toMap(), 'updatedBy': user.uid});
      await _queue.remove(SyncEntityType.contract, contract.id);
    } on FirebaseException {
      await _queue.enqueue(
        entityType: SyncEntityType.contract,
        operation: SyncOperationType.upsert,
        recordId: contract.id,
        payload: contract.toMap(),
      );
    }
  }

  Future<void> _syncDeleteRemoteOrQueue(String contractId) async {
    final database = firestore;
    final user = auth?.currentUser;
    final hasRemote = database != null && user != null;
    if (!hasRemote) {
      if (enqueueWhenNoRemote && !_canAttemptRemoteSync) {
        await _queue.enqueue(
          entityType: SyncEntityType.contract,
          operation: SyncOperationType.delete,
          recordId: contractId,
        );
      }
      return;
    }
    if (!_canAttemptRemoteSync) {
      await _queue.enqueue(
        entityType: SyncEntityType.contract,
        operation: SyncOperationType.delete,
        recordId: contractId,
      );
      return;
    }
    try {
      await database
          .collection('hospitais')
          .doc('principal')
          .collection('contratos')
          .doc(contractId)
          .delete();
      await _queue.remove(SyncEntityType.contract, contractId);
    } on FirebaseException {
      await _queue.enqueue(
        entityType: SyncEntityType.contract,
        operation: SyncOperationType.delete,
        recordId: contractId,
      );
    }
  }
}
