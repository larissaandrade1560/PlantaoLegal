import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/entities/exhaustion_forecast.dart';
import '../../models/plantao.dart';
import '../../services/battery_service.dart';
import '../providers/app_providers.dart';

/// Envolve o card num ProviderScope com os plantões do trabalhador exibido.
class ExhaustionForecastSection extends StatelessWidget {
  const ExhaustionForecastSection({super.key, required this.records, this.now});

  final List<Plantao> records;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [
        shiftRecordsProvider.overrideWithValue(records),
        if (now != null) clockProvider.overrideWithValue(() => now!),
      ],
      child: const ExhaustionForecastCard(),
    );
  }
}

class ExhaustionForecastCard extends ConsumerWidget {
  const ExhaustionForecastCard({super.key});

  static const _panel = Color(0xFF151C25);
  static const _line = Color(0xFF273140);
  static const _muted = Color(0xFF7C8896);
  static const _text = Color(0xFFE8ECF2);

  Color _colorFor(ExhaustionRisk risk) => switch (risk) {
    ExhaustionRisk.alto => batteryRedColor,
    ExhaustionRisk.moderado => batteryAmberColor,
    ExhaustionRisk.baixo => batteryBlueColor,
  };

  String _labelFor(ExhaustionRisk risk) => switch (risk) {
    ExhaustionRisk.alto => 'RISCO ALTO',
    ExhaustionRisk.moderado => 'RISCO MODERADO',
    ExhaustionRisk.baixo => 'RISCO BAIXO',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final forecast = ref.watch(exhaustionForecastProvider);
    final color = _colorFor(forecast.risk);
    final fmt = DateFormat('dd/MM');

    return Container(
      key: const Key('exhaustion-forecast-card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_outlined, size: 16, color: color),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'PREVISÃO DE EXAUSTÃO · 2 SEMANAS',
                  style: TextStyle(
                    color: _muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              Text(
                '${_labelFor(forecast.risk)} · ${forecast.maxProbabilityPercent}%',
                style: TextStyle(
                  color: color,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final week in forecast.weeks) ...[
            Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    '${fmt.format(week.start)}–${fmt.format(week.end.subtract(const Duration(days: 1)))}',
                    style: const TextStyle(color: _text, fontSize: 11.5),
                  ),
                ),
                Expanded(
                  child: Text(
                    '${formatCompactHours(week.scheduledHours)} agendadas · '
                    'carga ${formatCompactHours(week.projectedLoadHours)}',
                    style: const TextStyle(color: _muted, fontSize: 10.5),
                  ),
                ),
                Text(
                  '${week.probabilityPercent}%',
                  style: TextStyle(
                    color: _colorFor(
                      week.probability >= 0.7
                          ? ExhaustionRisk.alto
                          : week.probability >= 0.3
                          ? ExhaustionRisk.moderado
                          : ExhaustionRisk.baixo,
                    ),
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: week.probability,
                minHeight: 4,
                backgroundColor: _line,
                color: color,
              ),
            ),
            const SizedBox(height: 8),
          ],
          Text(
            'Chance de passar de ${forecast.limitHours.toInt()}h pela escala cadastrada '
            '+ média das últimas 4 semanas (${formatCompactHours(forecast.historicalWeeklyLoad)}/sem).',
            style: const TextStyle(color: _muted, fontSize: 9.5),
          ),
        ],
      ),
    );
  }
}
