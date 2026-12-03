import 'dart:math' as math;

import '../../models/plantao.dart';
import '../../services/fatigue_calculator.dart';
import '../entities/exhaustion_forecast.dart';

/// Caso de uso: estimar, pela escala futura cadastrada, a probabilidade de o
/// trabalhador ultrapassar o limite seguro nas próximas duas semanas.
///
/// Algoritmo (para cada janela de 7 dias a partir de hoje):
/// 1. carga agendada = horas dos plantões cadastrados + desgaste extra
///    (mesmo cálculo da Bateria Humana);
/// 2. horas esperadas a mais = 80% do que falta para chegar à carga
///    semanal média das últimas 4 semanas (plantões extras que costumam
///    surgir e ainda não foram cadastrados);
/// 3. probabilidade = curva logística centrada no limite (60h), com
///    escala de 5h: carga projetada = limite → 50%; limite + 10h → ~88%.
class ForecastExhaustion {
  const ForecastExhaustion({
    this.limitHours = 60,
    this.logisticScaleHours = 5,
    this.historyWeeks = 4,
    this.extraWeight = 0.8,
  });

  final double limitHours;
  final double logisticScaleHours;
  final int historyWeeks;
  final double extraWeight;

  ExhaustionForecast call({
    required List<Plantao> records,
    required DateTime now,
    String? employeeId,
  }) {
    final today = DateTime(now.year, now.month, now.day);
    final active = records
        .where((r) => r.deletedAt == null)
        .where((r) => employeeId == null || r.employeeId == employeeId)
        .toList();

    final historyStart = DateTime(
      today.year,
      today.month,
      today.day - 7 * historyWeeks,
    );
    final historyHours = _hoursBetween(active, historyStart, today);
    final historyFatigue = calculateFatigue(
      records: active,
      periodStart: historyStart,
      periodEnd: today,
    );
    final historicalWeeklyLoad =
        (historyHours + historyFatigue.totalPenaltyHours) / historyWeeks;

    final weeks = <WeekForecast>[];
    for (var w = 0; w < 2; w++) {
      final start = DateTime(today.year, today.month, today.day + 7 * w);
      final end = DateTime(today.year, today.month, today.day + 7 * (w + 1));
      final hours = _hoursBetween(active, start, end);
      final fatigue = calculateFatigue(
        records: active,
        periodStart: start,
        periodEnd: end,
      );
      final scheduledLoad = hours + fatigue.totalPenaltyHours;
      final extra =
          math.max(0.0, historicalWeeklyLoad - scheduledLoad) * extraWeight;
      final projected = scheduledLoad + extra;
      weeks.add(
        WeekForecast(
          start: start,
          end: end,
          scheduledHours: hours,
          fatiguePenaltyHours: fatigue.totalPenaltyHours,
          expectedExtraHours: extra,
          probability: _logistic(projected),
        ),
      );
    }

    return ExhaustionForecast(
      weeks: weeks,
      limitHours: limitHours,
      historicalWeeklyLoad: historicalWeeklyLoad,
    );
  }

  double _logistic(double projectedLoad) {
    final p =
        1 / (1 + math.exp(-(projectedLoad - limitHours) / logisticScaleHours));
    return p.clamp(0.01, 0.99).toDouble();
  }

  static double _hoursBetween(
    List<Plantao> records,
    DateTime start,
    DateTime end,
  ) {
    return records
        .where((r) {
          final d = DateTime(r.date.year, r.date.month, r.date.day);
          return !d.isBefore(start) && d.isBefore(end);
        })
        .fold(0.0, (sum, r) => sum + r.effectiveHours);
  }
}
