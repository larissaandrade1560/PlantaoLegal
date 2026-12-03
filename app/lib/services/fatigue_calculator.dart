import '../models/jornada.dart';
import '../models/plantao.dart';
import 'night_hours_calculator.dart';

/// Pesos do cálculo de fadiga da Bateria Humana (aditivo da Unidade II).
///
/// A bateria não depende apenas das horas trabalhadas: cada fator abaixo
/// soma "horas equivalentes de desgaste" à carga da semana.
const double nightHourExtraWeight = 0.5; // +0,5h por hora entre 22h e 5h
const double longShiftThresholdHours = 12; // a partir de 12h no mesmo plantão
const double longShiftExtraWeight = 0.5; // +0,5h por hora acima de 12h
const double minimumRestHours =
    11; // descanso mínimo entre jornadas (CLT art. 66)
const int consecutiveDaysThreshold =
    6; // a partir do 6º dia seguido (CLT art. 67)
const double consecutiveDayPenaltyHours = 4; // +4h por dia a partir do 6º

class FatigueBreakdown {
  const FatigueBreakdown({
    this.nightHours = 0,
    this.nightPenalty = 0,
    this.longShiftPenalty = 0,
    this.shortRestPenalty = 0,
    this.shortRestCount = 0,
    this.maxConsecutiveDays = 0,
    this.consecutivePenalty = 0,
  });

  final double nightHours;
  final double nightPenalty;
  final double longShiftPenalty;
  final double shortRestPenalty;
  final int shortRestCount;
  final int maxConsecutiveDays;
  final double consecutivePenalty;

  double get totalPenaltyHours =>
      nightPenalty + longShiftPenalty + shortRestPenalty + consecutivePenalty;

  static const empty = FatigueBreakdown();
}

DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

/// Calcula o desgaste extra dos plantões cujo dia está em [periodStart, periodEnd).
///
/// [records] pode conter plantões fora do período: eles são usados só como
/// contexto (descanso antes do primeiro plantão e sequência de dias seguidos).
FatigueBreakdown calculateFatigue({
  required List<Plantao> records,
  required DateTime periodStart,
  required DateTime periodEnd,
  String? employeeId,
}) {
  final start = _day(periodStart);
  final end = _day(periodEnd);
  final all =
      records
          .where((r) => r.deletedAt == null)
          .where((r) => employeeId == null || r.employeeId == employeeId)
          .toList()
        ..sort((a, b) => a.realStartUtc.compareTo(b.realStartUtc));

  bool inPeriod(Plantao r) {
    final d = _day(r.date);
    return !d.isBefore(start) && d.isBefore(end);
  }

  var nightHours = 0.0;
  var longShift = 0.0;
  var shortRest = 0.0;
  var shortRestCount = 0;

  for (var i = 0; i < all.length; i++) {
    final shift = all[i];
    if (!inPeriod(shift)) continue;

    try {
      final night = calculateNightHours(
        start: shift.start,
        end: shift.end,
        intervalStart: shift.intervalStart,
        intervalEnd: shift.intervalEnd,
        jornada: const Jornada(),
        timeZoneId: shift.timeZoneId,
      );
      nightHours += night.clock.inMinutes / 60;
    } on ArgumentError {
      // Intervalo incompleto: ignora apenas o componente noturno deste plantão.
    }

    final hours = shift.effectiveHours;
    if (hours > longShiftThresholdHours) {
      longShift += (hours - longShiftThresholdHours) * longShiftExtraWeight;
    }

    if (i > 0) {
      final restHours =
          shift.realStartUtc.difference(all[i - 1].realEndUtc).inMinutes / 60;
      if (restHours >= 0 && restHours < minimumRestHours) {
        shortRest += minimumRestHours - restHours;
        shortRestCount++;
      }
    }
  }

  // Dias seguidos trabalhados (considera o contexto anterior ao período).
  final workedDays = all.map((r) => _day(r.date)).toSet().toList()..sort();
  var streak = 0;
  var maxStreak = 0;
  var consecutivePenalty = 0.0;
  DateTime? previous;
  for (final day in workedDays) {
    final isNext =
        previous != null && _day(previous.add(const Duration(days: 1))) == day;
    streak = isNext ? streak + 1 : 1;
    previous = day;
    if (day.isBefore(start) || !day.isBefore(end)) continue;
    if (streak > maxStreak) maxStreak = streak;
    if (streak >= consecutiveDaysThreshold) {
      consecutivePenalty += consecutiveDayPenaltyHours;
    }
  }

  return FatigueBreakdown(
    nightHours: nightHours,
    nightPenalty: nightHours * nightHourExtraWeight,
    longShiftPenalty: longShift,
    shortRestPenalty: shortRest,
    shortRestCount: shortRestCount,
    maxConsecutiveDays: maxStreak,
    consecutivePenalty: consecutivePenalty,
  );
}

/// Desgaste extra da semana (segunda a domingo) que contém [referenceDate].
FatigueBreakdown calculateWeeklyFatigue({
  required List<Plantao> records,
  DateTime? referenceDate,
  String? employeeId,
}) {
  final ref = _day(referenceDate ?? DateTime.now());
  final weekStart = ref.subtract(Duration(days: ref.weekday - 1));
  return calculateFatigue(
    records: records,
    periodStart: weekStart,
    periodEnd: weekStart.add(const Duration(days: 7)),
    employeeId: employeeId,
  );
}

/// Média semanal do desgaste extra no mês de [month] (mesma base da média
/// semanal de horas usada na visualização mensal e no relatório).
FatigueBreakdown calculateMonthlyAverageWeeklyFatigue({
  required List<Plantao> records,
  required DateTime month,
  String? employeeId,
}) {
  final start = DateTime(month.year, month.month, 1);
  final end = DateTime(month.year, month.month + 1, 1);
  final daysInMonth = end.difference(start).inDays;
  final f = calculateFatigue(
    records: records,
    periodStart: start,
    periodEnd: end,
    employeeId: employeeId,
  );
  final factor = 7 / daysInMonth;
  return FatigueBreakdown(
    nightHours: f.nightHours * factor,
    nightPenalty: f.nightPenalty * factor,
    longShiftPenalty: f.longShiftPenalty * factor,
    shortRestPenalty: f.shortRestPenalty * factor,
    shortRestCount: f.shortRestCount,
    maxConsecutiveDays: f.maxConsecutiveDays,
    consecutivePenalty: f.consecutivePenalty * factor,
  );
}
