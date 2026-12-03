/// Entidades da previsão de exaustão (camada de domínio, sem Flutter).
enum ExhaustionRisk { baixo, moderado, alto }

class WeekForecast {
  const WeekForecast({
    required this.start,
    required this.end,
    required this.scheduledHours,
    required this.fatiguePenaltyHours,
    required this.expectedExtraHours,
    required this.probability,
  });

  /// Primeiro dia da janela (inclusivo) e dia seguinte ao último (exclusivo).
  final DateTime start;
  final DateTime end;

  /// Horas dos plantões já cadastrados na janela.
  final double scheduledHours;

  /// Desgaste extra (noturno, descanso curto, dias seguidos, plantões longos).
  final double fatiguePenaltyHours;

  /// Horas que ainda devem aparecer, estimadas pelo histórico recente.
  final double expectedExtraHours;

  /// Probabilidade (0 a 1) de a carga passar do limite seguro.
  final double probability;

  double get projectedLoadHours =>
      scheduledHours + fatiguePenaltyHours + expectedExtraHours;

  int get probabilityPercent => (probability * 100).round();
}

class ExhaustionForecast {
  const ExhaustionForecast({
    required this.weeks,
    required this.limitHours,
    required this.historicalWeeklyLoad,
  });

  final List<WeekForecast> weeks;
  final double limitHours;

  /// Carga semanal média das últimas 4 semanas (horas + desgaste).
  final double historicalWeeklyLoad;

  double get maxProbability => weeks.isEmpty
      ? 0
      : weeks.map((w) => w.probability).reduce((a, b) => a > b ? a : b);

  int get maxProbabilityPercent => (maxProbability * 100).round();

  ExhaustionRisk get risk {
    final p = maxProbability;
    if (p >= 0.7) return ExhaustionRisk.alto;
    if (p >= 0.3) return ExhaustionRisk.moderado;
    return ExhaustionRisk.baixo;
  }
}
