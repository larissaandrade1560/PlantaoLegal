import '../services/shift_time_calculator.dart';

class Plantao {
  Plantao({
    required this.id,
    required this.date,
    required this.start,
    required this.end,
    required this.regularHours,
    this.activity = 'Não informado',
    this.employeeId,
    this.employeeName,
    this.contractId,
    this.contractName,
    this.intervalStart,
    this.intervalEnd,
    this.timeZoneId,
    this.createdBy,
    this.deletedAt,
    this.deletedBy,
  });

  final String id;
  final DateTime date;
  final DateTime start;
  final DateTime end;
  final double regularHours;
  final String activity;
  final String? employeeId;
  final String? employeeName;
  final String? contractId;
  final String? contractName;
  final DateTime? intervalStart;
  final DateTime? intervalEnd;
  final String? timeZoneId;
  final String? createdBy;
  final DateTime? deletedAt;
  final String? deletedBy;

  ResolvedShiftBounds get resolvedBounds =>
      resolveShiftBounds(start: start, end: end, timeZoneId: timeZoneId);

  DateTime get realStartUtc => resolvedBounds.startUtc;

  DateTime get realEndUtc => resolvedBounds.endUtc;

  Duration get duration => resolvedBounds.duration;

  double get durationHours => duration.inMinutes / 60;

  Duration get intervalDuration => resolveBreakDuration(
    shiftStart: start,
    shiftEnd: end,
    intervalStart: intervalStart,
    intervalEnd: intervalEnd,
    timeZoneId: timeZoneId,
  );

  Duration get effectiveDuration {
    final result = duration - intervalDuration;
    return result.isNegative ? Duration.zero : result;
  }

  double get effectiveHours => effectiveDuration.inMinutes / 60;

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'regularHours': regularHours,
        'activity': activity,
        'employeeId': employeeId,
        'employeeName': employeeName,
        'contractId': contractId,
        'contractName': contractName,
        'intervalStart': intervalStart?.toIso8601String(),
        'intervalEnd': intervalEnd?.toIso8601String(),
        'timeZoneId': timeZoneId,
        'createdBy': createdBy,
        'deletedAt': deletedAt?.toIso8601String(),
        'deletedBy': deletedBy,
      };

  factory Plantao.fromMap(Map<String, dynamic> map) => Plantao(
        id: map['id'] as String,
        date: DateTime.parse(map['date'] as String),
        start: DateTime.parse(map['start'] as String),
        end: DateTime.parse(map['end'] as String),
        regularHours: (map['regularHours'] as num?)?.toDouble() ?? 0,
        activity: map['activity'] as String? ?? 'Não informado',
        employeeId: map['employeeId'] as String?,
        employeeName: map['employeeName'] as String?,
        contractId: map['contractId'] as String?,
        contractName: map['contractName'] as String?,
        intervalStart: map['intervalStart'] == null
            ? null
            : DateTime.parse(map['intervalStart'] as String),
        intervalEnd: map['intervalEnd'] == null
            ? null
            : DateTime.parse(map['intervalEnd'] as String),
        timeZoneId: map['timeZoneId'] as String?,
        createdBy: map['createdBy'] as String?,
        deletedAt: map['deletedAt'] == null
            ? null
            : DateTime.parse(map['deletedAt'] as String),
        deletedBy: map['deletedBy'] as String?,
      );
}
