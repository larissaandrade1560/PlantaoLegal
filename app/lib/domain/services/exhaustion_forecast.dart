import 'dart:math' as math;

import '../../core/utils/date_utils.dart';
import '../entities/plantao.dart';
import 'workload_calculator.dart';

class PrevisaoSemana {
  const PrevisaoSemana({
    required this.inicio,
    required this.horasAgendadas,
    required this.horasProjetadas,
    required this.probabilidade,
  });

  final DateTime inicio;

  /// Horas já cadastradas (passadas + escala futura) na semana.
  final double horasAgendadas;

  /// Horas agendadas + estimativa para os dias ainda sem escala.
  final double horasProjetadas;

  /// Probabilidade (0–1) de ultrapassar 60h na semana.
  final double probabilidade;
}

class PrevisaoExaustao {
  const PrevisaoExaustao({required this.semanas, required this.mediaHistorica});

  final List<PrevisaoSemana> semanas;

  /// Média de horas das últimas 4 semanas completas.
  final double mediaHistorica;

  /// Probabilidade de ultrapassar o limite em pelo menos uma das semanas.
  double get probabilidade =>
      1 - semanas.fold<double>(1, (acc, s) => acc * (1 - s.probabilidade));
}

/// Algoritmo de previsão de exaustão para as próximas duas semanas.
///
/// 1. Soma as horas já cadastradas (escala futura) em cada semana.
/// 2. Para os dias ainda sem plantão, projeta horas usando a média diária
///    das últimas 4 semanas (o padrão histórico do trabalhador).
/// 3. Converte a carga projetada em probabilidade com uma curva logística
///    centrada em 60h: 60h → 50%, 70h → ~88%, 50h → ~12%.
class ExhaustionForecast {
  const ExhaustionForecast._();

  static const double escala = 5; // suavidade da curva logística (horas)

  static PrevisaoExaustao prever(Iterable<Plantao> plantoes, DateTime agora) {
    final ativos = WorkloadCalculator.ativos(plantoes).toList();
    final semanaAtual = inicioDaSemana(agora);

    // Média histórica: últimas 4 semanas completas.
    var soma = 0.0;
    for (var i = 1; i <= 4; i++) {
      final ini = DateTime(
        semanaAtual.year,
        semanaAtual.month,
        semanaAtual.day - 7 * i,
      );
      soma += WorkloadCalculator.horasNaSemana(ativos, ini);
    }
    final media = soma / 4;
    final mediaDiaria = media / 7;

    final semanas = <PrevisaoSemana>[];
    for (var s = 0; s < 2; s++) {
      final ini = DateTime(
        semanaAtual.year,
        semanaAtual.month,
        semanaAtual.day + 7 * s,
      );
      final fim = DateTime(ini.year, ini.month, ini.day + 7);
      final agendadas = WorkloadCalculator.horasNoIntervalo(ativos, ini, fim);

      // Dias futuros desta semana que ainda não têm nenhum plantão.
      var diasLivres = 0;
      for (var d = 0; d < 7; d++) {
        final dia = DateTime(ini.year, ini.month, ini.day + d);
        final fimDia = DateTime(dia.year, dia.month, dia.day + 1);
        if (!fimDia.isAfter(agora)) continue;
        final ocupado = ativos.any((p) => p.horasEntre(dia, fimDia) > 0);
        if (!ocupado) diasLivres++;
      }
      final projetadas = agendadas + diasLivres * mediaDiaria;
      final prob =
          1 / (1 + math.exp(-(projetadas - kLimiteSemanalHoras) / escala));
      semanas.add(
        PrevisaoSemana(
          inicio: ini,
          horasAgendadas: agendadas,
          horasProjetadas: projetadas,
          probabilidade: prob,
        ),
      );
    }
    return PrevisaoExaustao(semanas: semanas, mediaHistorica: media);
  }
}
