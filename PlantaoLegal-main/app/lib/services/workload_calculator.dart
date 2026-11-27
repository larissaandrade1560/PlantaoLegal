import '../models/employee.dart';
import '../models/plantao.dart';

class EmployeeMonthlyWorkload {
  const EmployeeMonthlyWorkload({
    required this.workedHours,
    required this.expectedHours,
    required this.shiftCount,
  });

  final double workedHours;
  final double expectedHours;
  final int shiftCount;

  double get balanceHours => workedHours - expectedHours;
}

EmployeeMonthlyWorkload calculateEmployeeMonthlyWorkload({
  required Employee employee,
  required List<Plantao> records,
  required DateTime month,
}) {
  final monthStart = DateTime(month.year, month.month);
  final monthEnd = DateTime(month.year, month.month + 1);
  final hireDate = DateTime(
    employee.hireDate.year,
    employee.hireDate.month,
    employee.hireDate.day,
  );
  var employmentStart = hireDate.isAfter(monthStart) ? hireDate : monthStart;
  var employmentEnd = monthEnd;
  final archivedAt = employee.archivedAt;
  if (archivedAt != null) {
    final lastEmploymentDay = DateTime(
      archivedAt.year,
      archivedAt.month,
      archivedAt.day,
    ).add(const Duration(days: 1));
    if (lastEmploymentDay.isBefore(employmentEnd)) {
      employmentEnd = lastEmploymentDay;
    }
  }
  if (employmentStart.isAfter(employmentEnd)) {
    employmentStart = employmentEnd;
  }

  final employmentDays = employmentEnd.difference(employmentStart).inDays;
  final expectedHours = employee.jornada.weeklyHours * employmentDays / 7;
  final monthlyRecords = records
      .where(
        (record) {
          final recordDay = DateTime(
            record.date.year,
            record.date.month,
            record.date.day,
          );
          return record.employeeId == employee.id &&
              record.date.year == month.year &&
              record.date.month == month.month &&
              !recordDay.isBefore(employmentStart) &&
              recordDay.isBefore(employmentEnd);
        },
      )
      .toList();
  final workedHours = monthlyRecords.fold(
    0.0,
    (total, record) => total + record.effectiveHours,
  );

  return EmployeeMonthlyWorkload(
    workedHours: workedHours,
    expectedHours: expectedHours,
    shiftCount: monthlyRecords.length,
  );
}
