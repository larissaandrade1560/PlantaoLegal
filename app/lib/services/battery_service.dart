import 'package:flutter/material.dart';

import '../models/plantao.dart';
import 'fatigue_calculator.dart';

export 'fatigue_calculator.dart';

const double weeklySafeLimitHours = 60;
const Color batteryBackgroundColor = Color(0xFF0B0F14);
const Color batteryBlueColor = Color(0xFF589CFF);
const Color batteryAmberColor = Color(0xFFD9A63B);
const Color batteryRedColor = Color(0xFFE5484D);

class HumanBatterySnapshot {
  const HumanBatterySnapshot({
    required this.percent,
    required this.weeklyHours,
    required this.weeklyLimitHours,
    required this.label,
    required this.color,
    required this.isOverloaded,
    this.contractCount = 0,
    this.fatigue = FatigueBreakdown.empty,
  });

  final int percent;
  final double weeklyHours;
  final double weeklyLimitHours;
  final String label;
  final Color color;
  final bool isOverloaded;
  final int contractCount;

  /// Desgaste extra (noturno, descanso curto, dias seguidos, plantão longo).
  final FatigueBreakdown fatigue;

  /// Carga equivalente usada no percentual: horas + desgaste extra.
  double get fatigueLoadHours => weeklyHours + fatigue.totalPenaltyHours;

  double get remainingHours =>
      (weeklyLimitHours - weeklyHours).clamp(0, weeklyLimitHours).toDouble();

  double get exceededHours =>
      (weeklyHours - weeklyLimitHours).clamp(0, double.infinity).toDouble();
}

DateTime weekStartForDate(DateTime date) {
  final day = DateTime(date.year, date.month, date.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

String formatCompactHours(double hours) {
  final totalMinutes = (hours * 60).round();
  if (totalMinutes == 0) return '0:00';
  final isNegative = totalMinutes < 0;
  final absoluteMinutes = totalMinutes.abs();
  final h = absoluteMinutes ~/ 60;
  final m = absoluteMinutes % 60;
  final sign = isNegative ? '-' : '';
  return '$sign$h:${m.toString().padLeft(2, '0')}';
}

/// Cálculo consolidado da Bateria Humana (referência NR-17 / OMS: 60h semanais).
///
/// A bateria não depende apenas das horas: o percentual usa a carga
/// equivalente = horas trabalhadas + desgaste extra ([fatigue]), que soma
/// horas noturnas, descanso entre jornadas abaixo de 11h, dias consecutivos
/// e plantões acima de 12h (ver `fatigue_calculator.dart`).
/// 100% = descansado; 20% = exausto (limite seguro atingido).
HumanBatterySnapshot calculateHumanBatterySnapshot(
  double weeklyHours, {
  double weeklyLimitHours = weeklySafeLimitHours,
  int contractCount = 0,
  FatigueBreakdown fatigue = FatigueBreakdown.empty,
}) {
  final safeLimit = weeklyLimitHours <= 0
      ? weeklySafeLimitHours
      : weeklyLimitHours;
  final load = weeklyHours + fatigue.totalPenaltyHours;
  final rawPercent = load <= safeLimit
      ? 100 - (load / safeLimit * 80)
      : 20 - (((load - safeLimit) / 20) * 15);
  final percent = rawPercent.round().clamp(5, 100);
  final isOverloaded = weeklyHours > safeLimit || load > safeLimit;

  if (isOverloaded) {
    return HumanBatterySnapshot(
      percent: percent,
      weeklyHours: weeklyHours,
      weeklyLimitHours: safeLimit,
      label: 'RISCO DE FADIGA',
      color: batteryRedColor,
      isOverloaded: true,
      contractCount: contractCount,
      fatigue: fatigue,
    );
  }
  if (load >= safeLimit * 0.5) {
    return HumanBatterySnapshot(
      percent: percent,
      weeklyHours: weeklyHours,
      weeklyLimitHours: safeLimit,
      label: 'MODERADO',
      color: batteryAmberColor,
      isOverloaded: false,
      contractCount: contractCount,
      fatigue: fatigue,
    );
  }
  return HumanBatterySnapshot(
    percent: percent,
    weeklyHours: weeklyHours,
    weeklyLimitHours: safeLimit,
    label: 'DESCANSADO',
    color: batteryBlueColor,
    isOverloaded: false,
    contractCount: contractCount,
    fatigue: fatigue,
  );
}

/// Consolida todos os plantões da semana de um empregado somando as horas de
/// TODOS os seus contratos em tempo real, com o desgaste extra da semana.
HumanBatterySnapshot calculateEmployeeWeeklyBattery({
  required String employeeId,
  required List<Plantao> records,
  DateTime? referenceDate,
  double weeklyLimitHours = weeklySafeLimitHours,
}) {
  final weekStart = weekStartForDate(referenceDate ?? DateTime.now());
  final weekEnd = weekStart.add(const Duration(days: 7));
  final employeeWeekRecords = records.where((record) {
    if (record.employeeId != employeeId) return false;
    final day = DateTime(record.date.year, record.date.month, record.date.day);
    return !day.isBefore(weekStart) && day.isBefore(weekEnd);
  }).toList();

  final totalHours = employeeWeekRecords.fold(
    0.0,
    (total, record) => total + record.effectiveHours,
  );
  final contractIds = employeeWeekRecords
      .map((record) => record.contractId)
      .whereType<String>()
      .where((id) => id.isNotEmpty)
      .toSet();

  return calculateHumanBatterySnapshot(
    totalHours,
    weeklyLimitHours: weeklyLimitHours,
    contractCount: contractIds.length,
    fatigue: calculateWeeklyFatigue(
      records: records,
      referenceDate: referenceDate,
      employeeId: employeeId,
    ),
  );
}

/// Soma as horas trabalhadas de um contrato específico na semana de referência.
double calculateContractWeeklyHours({
  required String contractId,
  required List<Plantao> records,
  DateTime? referenceDate,
}) {
  final weekStart = weekStartForDate(referenceDate ?? DateTime.now());
  final weekEnd = weekStart.add(const Duration(days: 7));
  return records
      .where((record) {
        if (record.contractId != contractId) return false;
        final day = DateTime(
          record.date.year,
          record.date.month,
          record.date.day,
        );
        return !day.isBefore(weekStart) && day.isBefore(weekEnd);
      })
      .fold(0.0, (total, record) => total + record.effectiveHours);
}

class HumanBatteryIcon extends StatelessWidget {
  const HumanBatteryIcon({
    super.key,
    required this.percent,
    required this.color,
    this.width = 58,
    this.height = 96,
    this.showPercent = true,
  });

  final int percent;
  final Color color;
  final double width;
  final double height;
  final bool showPercent;

  @override
  Widget build(BuildContext context) {
    final capHeight = (height * 0.08).clamp(3.0, 8.0);
    final bodyHeight = height - capHeight;
    final factor = (percent / 100).clamp(0.06, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: width * 0.42,
          height: capHeight,
          decoration: BoxDecoration(
            color: const Color(0xFF3A4452),
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(capHeight * 0.55),
            ),
          ),
        ),
        Container(
          width: width,
          height: bodyHeight,
          padding: EdgeInsets.all(showPercent ? 4 : 2),
          decoration: BoxDecoration(
            color: batteryBackgroundColor,
            border: Border.all(
              color: const Color(0xFF3A4452),
              width: showPercent ? 2 : 1.4,
            ),
            borderRadius: BorderRadius.circular(showPercent ? 10 : 5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(showPercent ? 6 : 3),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Align(
                  alignment: Alignment.bottomCenter,
                  child: FractionallySizedBox(
                    heightFactor: factor,
                    widthFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(
                          showPercent ? 4 : 1.5,
                        ),
                      ),
                    ),
                  ),
                ),
                if (showPercent)
                  Center(
                    child: Text(
                      '$percent%',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class EmployeeBatteryBadge extends StatelessWidget {
  const EmployeeBatteryBadge({
    super.key,
    required this.snapshot,
    this.compact = true,
  });

  final HumanBatterySnapshot snapshot;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Bateria Humana: ${snapshot.percent}% (${snapshot.label}) • '
          '${formatCompactHours(snapshot.weeklyHours)}/${snapshot.weeklyLimitHours.toInt()}h na semana',
      child: Semantics(
        label:
            'Bateria ${snapshot.percent} por cento, ${snapshot.label}, '
            '${formatCompactHours(snapshot.weeklyHours)} na semana',
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 10,
            vertical: compact ? 5 : 7,
          ),
          decoration: BoxDecoration(
            color: snapshot.color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: snapshot.color.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HumanBatteryIcon(
                percent: snapshot.percent,
                color: snapshot.color,
                width: compact ? 16 : 20,
                height: compact ? 26 : 32,
                showPercent: false,
              ),
              const SizedBox(width: 7),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${snapshot.percent}%',
                    style: TextStyle(
                      color: snapshot.color,
                      fontSize: compact ? 11 : 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    formatCompactHours(snapshot.weeklyHours),
                    style: const TextStyle(
                      color: Color(0xFF8A95A5),
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
