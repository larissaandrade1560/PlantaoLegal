import 'jornada.dart';

class Employee {
  const Employee({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.department,
    required this.hireDate,
    required this.active,
    this.phone = '',
    this.salary,
    this.jornada = const Jornada(),
    this.changedAt,
    this.archivedAt,
  });

  final String id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String department;
  final DateTime hireDate;
  final bool active;
  final double? salary;
  final Jornada jornada;
  final DateTime? changedAt;
  final DateTime? archivedAt;

  bool get isNewHire {
    final today = DateTime.now();
    final hired = DateTime(hireDate.year, hireDate.month, hireDate.day);
    final currentDay = DateTime(today.year, today.month, today.day);
    final daysSinceHire = currentDay.difference(hired).inDays;
    return active && daysSinceHire >= 0 && daysSinceHire <= 30;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'department': department,
        'hireDate': hireDate.toIso8601String(),
        'status': active ? 'Ativo' : 'Desligado',
        'salary': salary,
        'jornada': jornada.toMap(),
        'changedAt': changedAt?.toIso8601String(),
        'archivedAt': archivedAt?.toIso8601String(),
      };

  Map<String, dynamic> toFirestoreMap() {
    final map = toMap()..remove('salary');
    return map;
  }

  factory Employee.fromMap(Map<String, dynamic> map) => Employee(
        id: map['id'] as String,
        name: map['name'] as String,
        email: map['email'] as String,
        phone: map['phone'] as String? ?? '',
        role: map['role'] as String,
        department: map['department'] as String,
        hireDate: DateTime.parse(map['hireDate'] as String),
        active: map['status'] == 'Ativo',
        salary: (map['salary'] as num?)?.toDouble(),
        jornada: Jornada.fromMap(map['jornada'] as Map<String, dynamic>?),
        changedAt: map['changedAt'] == null
            ? null
            : DateTime.parse(map['changedAt'] as String),
        archivedAt: map['archivedAt'] == null
            ? null
            : DateTime.parse(map['archivedAt'] as String),
      );
}
