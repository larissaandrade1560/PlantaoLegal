import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/employee.dart';

class EmployeeRepository {
  const EmployeeRepository({this.firestore, this.auth});

  final FirebaseFirestore? firestore;
  final FirebaseAuth? auth;
  static const _storageKey = 'plantao_legal_employees';
  static const _removedIdsKey = 'plantao_legal_removed_employee_ids';
  static const _localEditedIdsKey = 'plantao_legal_edited_employee_ids';

  Future<List<Employee>> load({String? employeeId}) async {
    final removedIds = await _loadIdSet(_removedIdsKey);
    final editedIds = await _loadIdSet(_localEditedIdsKey);
    final localEmployees = (await _loadLocalOnly())
        .where((employee) => !removedIds.contains(employee.id))
        .toList();
    final remoteEmployees = <Employee>[];

    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      try {
        final collection = database
            .collection('hospitais')
            .doc('principal')
            .collection('funcionarios');
        if (employeeId != null) {
          final snapshot = await collection.doc(employeeId).get();
          final data = snapshot.data();
          if (data != null && !removedIds.contains(employeeId)) {
            remoteEmployees.add(_employeeFromFirestore(employeeId, data));
          }
        } else {
          final snapshot = await collection.get();
          remoteEmployees.addAll(
            snapshot.docs
                .where((document) => !removedIds.contains(document.id))
                .map(
                  (document) =>
                      _employeeFromFirestore(document.id, document.data()),
                ),
          );
        }
      } on FirebaseException {
        // Fallback offline/local caso as regras da nuvem ainda não liberem leitura.
      }
    }

    if (database != null && user != null) {
      final merged = _mergeEmployees(
        remoteEmployees,
        localEmployees,
        localEditedIds: editedIds,
      );
      if (employeeId != null) {
        return merged.where((employee) => employee.id == employeeId).toList();
      }
      return merged;
    }

    if (localEmployees.isEmpty) {
      final fallback = _sampleEmployees
          .where((employee) => !removedIds.contains(employee.id))
          .toList();
      if (employeeId != null) {
        return fallback
            .where((employee) => employee.id == employeeId)
            .toList();
      }
      return fallback;
    }

    if (employeeId != null) {
      return localEmployees
          .where((employee) => employee.id == employeeId)
          .toList();
    }
    return localEmployees;
  }

  Future<void> upsertLocal(Employee employee) async {
    final removedIds = await _loadIdSet(_removedIdsKey);
    if (removedIds.remove(employee.id)) {
      await _saveIdSet(_removedIdsKey, removedIds);
    }

    final current = List<Employee>.from(await _loadLocalOnly());
    final index = current.indexWhere((item) => item.id == employee.id);
    if (index == -1) {
      current.insert(0, employee);
    } else {
      current[index] = employee;
    }
    await _saveLocalOnly(current);

    final editedIds = await _loadIdSet(_localEditedIdsKey);
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      try {
        await database
            .collection('hospitais')
            .doc('principal')
            .collection('funcionarios')
            .doc(employee.id)
            .set(employee.toFirestoreMap());
        if (editedIds.remove(employee.id)) {
          await _saveIdSet(_localEditedIdsKey, editedIds);
        }
      } on FirebaseException {
        // Permanece salvo localmente sem ser sobrescrito por dados antigos da nuvem.
        if (editedIds.add(employee.id)) {
          await _saveIdSet(_localEditedIdsKey, editedIds);
        }
      }
    }
  }

  Future<void> removeLocal(String employeeId) async {
    final current = List<Employee>.from(await _loadLocalOnly());
    final hadEntry = current.any((item) => item.id == employeeId);
    if (hadEntry) {
      current.removeWhere((item) => item.id == employeeId);
      await _saveLocalOnly(current);
    }
    final removedIds = await _loadIdSet(_removedIdsKey);
    if (removedIds.add(employeeId)) {
      await _saveIdSet(_removedIdsKey, removedIds);
    }
    final editedIds = await _loadIdSet(_localEditedIdsKey);
    if (editedIds.remove(employeeId)) {
      await _saveIdSet(_localEditedIdsKey, editedIds);
    }
  }

  Future<void> save(List<Employee> employees) async {
    await _saveLocalOnly(employees);

    final editedIds = await _loadIdSet(_localEditedIdsKey);
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      try {
        final collection = database
            .collection('hospitais')
            .doc('principal')
            .collection('funcionarios');
        for (var start = 0; start < employees.length; start += 500) {
          final batch = database.batch();
          for (final employee in employees.skip(start).take(500)) {
            batch.set(collection.doc(employee.id), employee.toFirestoreMap());
          }
          await batch.commit();
        }
        editedIds.removeAll(employees.map((e) => e.id));
        await _saveIdSet(_localEditedIdsKey, editedIds);
      } on FirebaseException {
        // Mantém a persistência local prioritária em caso de restrição remota.
        editedIds.addAll(employees.map((e) => e.id));
        await _saveIdSet(_localEditedIdsKey, editedIds);
      }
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

  Future<List<Employee>> _loadLocalOnly() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_storageKey);
    if (stored == null || stored.isEmpty) return const [];
    final decoded = jsonDecode(stored) as List<dynamic>;
    return decoded
        .map((item) => Employee.fromMap(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> _saveLocalOnly(List<Employee> employees) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(
      _storageKey,
      jsonEncode(employees.map((employee) => employee.toMap()).toList()),
    );
    if (!saved) {
      throw StateError(
        'Não foi possível salvar os funcionários no dispositivo.',
      );
    }
  }

  List<Employee> _mergeEmployees(
    List<Employee> remote,
    List<Employee> local, {
    Set<String> localEditedIds = const {},
  }) {
    final byId = <String, Employee>{};
    for (final employee in local) {
      byId[employee.id] = employee;
    }
    for (final employee in remote) {
      if (localEditedIds.contains(employee.id) &&
          byId.containsKey(employee.id)) {
        continue;
      }
      byId[employee.id] = employee;
    }
    return byId.values.toList();
  }

  Employee _employeeFromFirestore(String id, Map<String, dynamic> data) {
    return Employee.fromMap({...data, 'id': id});
  }
}

final List<Employee> _sampleEmployees = [
  Employee(
    id: '1',
    name: 'Mariana Costa',
    email: 'mariana@hrmasters.com',
    phone: '(31) 98765-4321',
    role: 'Médico plantonista',
    department: 'Equipe médica',
    hireDate: DateTime(2026, 11, 3),
    active: true,
    salary: 5200,
  ),
  Employee(
    id: '2',
    name: 'Rafael Mendes',
    email: 'rafael@hrmasters.com',
    phone: '(31) 97654-3210',
    role: 'Enfermeiro',
    department: 'Equipe de enfermagem',
    hireDate: DateTime(2022, 8, 1),
    active: true,
    salary: 8400,
    changedAt: DateTime(2026, 10, 1),
  ),
  Employee(
    id: '3',
    name: 'Camila Oliveira',
    email: 'camila@hrmasters.com',
    phone: '(31) 96543-2109',
    role: 'Técnico em radiologia',
    department: 'Diagnóstico e apoio terapêutico',
    hireDate: DateTime(2024, 1, 8),
    active: true,
    salary: 4900,
  ),
  Employee(
    id: '4',
    name: 'Pedro Almeida',
    email: 'pedro@hrmasters.com',
    phone: '(31) 95432-1098',
    role: 'Auxiliar de limpeza / higienização',
    department: 'Serviços gerais e apoio',
    hireDate: DateTime(2023, 6, 20),
    active: false,
    salary: 3600,
    archivedAt: DateTime(2025, 12, 15),
  ),
  Employee(
    id: '5',
    name: 'Juliana Santos',
    email: 'juliana@hrmasters.com',
    phone: '(31) 94321-0987',
    role: 'Analista de recursos humanos',
    department: 'Administrativo',
    hireDate: DateTime(2021, 11, 10),
    active: true,
    salary: 6100,
  ),
];
