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

  Future<List<Employee>> load({String? employeeId}) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
      final collection = database
          .collection('hospitais')
          .doc('principal')
          .collection('funcionarios');
      if (employeeId != null) {
        final snapshot = await collection.doc(employeeId).get();
        final data = snapshot.data();
        return data == null ? [] : [_employeeFromFirestore(employeeId, data)];
      }
      final snapshot = await collection.get();
      return snapshot.docs
          .map(
            (document) => _employeeFromFirestore(document.id, document.data()),
          )
          .toList();
    }

    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_storageKey);
    if (stored == null) return _sampleEmployees;

    final decoded = jsonDecode(stored) as List<dynamic>;
    return decoded
        .map((item) => Employee.fromMap(item as Map<String, dynamic>))
        .toList();
  }

  Future<void> save(List<Employee> employees) async {
    final database = firestore;
    final user = auth?.currentUser;
    if (database != null && user != null) {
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
      return;
    }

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
    department: 'Área assistencial',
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
    department: 'Área assistencial',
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
    role: 'Técnico de radiologia',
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
    role: 'Auxiliar de higienização',
    department: 'Apoio operacional e hotelaria hospitalar',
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
    role: 'Analista de RH',
    department: 'Área administrativa e financeira',
    hireDate: DateTime(2021, 11, 10),
    active: true,
    salary: 6100,
  ),
];
