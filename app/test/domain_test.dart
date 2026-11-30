import 'package:flutter_test/flutter_test.dart';
import 'package:plantaolegal/core/utils/date_utils.dart';
import 'package:plantaolegal/domain/entities/contrato.dart';
import 'package:plantaolegal/domain/services/battery_calculator.dart';
import 'package:plantaolegal/domain/services/conflict_detector.dart';
import 'package:plantaolegal/domain/services/exhaustion_forecast.dart';
import 'package:plantaolegal/domain/services/monthly_stats.dart';
import 'package:plantaolegal/domain/services/workload_calculator.dart';

import 'helpers/fakes.dart';

void main() {
  group('Cálculo de datas e carga horária', () {
    test('plantão 19h → 7h atravessa a meia-noite e dura 12h', () {
      final inicio = DateTime(2026, 10, 1, 19);
      final fim = calcularFim(inicioLocal: inicio, horaFim: 7, minutoFim: 0);
      expect(fim, DateTime(2026, 10, 2, 7));
      expect(plantao('a', inicio, fim).horas, 12);
    });

    test('duração usa instantes UTC: imune a horário de verão e fusos', () {
      // 01:00 UTC → 13:00 UTC: 12h, independentemente do fuso do aparelho
      // ou de o relógio local ter sido adiantado/atrasado durante a noite.
      final p = plantao(
        'dst',
        DateTime.utc(2026, 3, 8, 1),
        DateTime.utc(2026, 3, 8, 13),
      );
      expect(p.horas, 12);
      // O mesmo instante expresso em outro fuso dá a mesma duração.
      final mesmo = plantao(
        'tz',
        DateTime.utc(2026, 3, 8, 1).toLocal(),
        DateTime.utc(2026, 3, 8, 13).toLocal(),
      );
      expect(mesmo.horas, 12);
    });

    test('plantão de domingo para segunda é dividido entre as semanas', () {
      final p = plantao(
        'virada',
        DateTime(2026, 10, 4, 19), // domingo
        DateTime(2026, 10, 5, 7), // segunda
      );
      expect(WorkloadCalculator.horasNaSemana([p], DateTime(2026, 10, 1)), 5);
      expect(WorkloadCalculator.horasNaSemana([p], DateTime(2026, 10, 6)), 7);
    });

    test('plantão de vários dias (36h) e horas noturnas', () {
      final ini = DateTime(2026, 10, 5, 7);
      final fim = calcularFim(
        inicioLocal: ini,
        horaFim: 19,
        minutoFim: 0,
        diasExtras: 1,
      );
      final p = plantao('longo', ini, fim);
      expect(p.horas, 36);
      // Uma noite completa (22h–5h) = 7h noturnas.
      expect(WorkloadCalculator.horasNoturnas(p), 7);
    });
  });

  group('Detecção de conflitos de escala', () {
    test('detecta sobreposição entre plantões de vínculos diferentes', () {
      final a = plantao(
        'a',
        DateTime(2026, 10, 1, 7),
        DateTime(2026, 10, 1, 19),
      );
      final b = plantao(
        'b',
        DateTime(2026, 10, 1, 18),
        DateTime(2026, 10, 2, 6),
        contrato: 'c2',
      );
      final alertas = ConflictDetector.validarNovo(b, [a]);
      expect(alertas.any((x) => x.tipo == TipoAlerta.sobreposicao), isTrue);
      expect(alertas.firstWhere((x) => x.bloqueante).plantaoIds, contains('a'));
    });

    test('alerta descanso < 11h e jornada acima de 24h', () {
      final a = plantao(
        'a',
        DateTime(2026, 10, 1, 7),
        DateTime(2026, 10, 1, 19),
      );
      final b = plantao(
        'b',
        DateTime(2026, 10, 2, 1),
        DateTime(2026, 10, 3, 3),
      );
      final alertas = ConflictDetector.validarNovo(b, [a]);
      expect(
        alertas.map((x) => x.tipo),
        containsAll([
          TipoAlerta.descansoInsuficiente,
          TipoAlerta.jornadaIlegal,
        ]),
      );
      expect(alertas.any((x) => x.bloqueante), isFalse);
    });

    test('alerta quando o limite semanal do vínculo é excedido', () {
      final c = Contrato(
        id: 'c1',
        instituicao: 'Hospital A',
        cargaHorariaSemanal: 24,
        limiteSemanal: 24,
        remuneracao: 0,
        tipoRemuneracao: TipoRemuneracao.porHora,
        updatedAt: DateTime.utc(2026),
      );
      final ps = [
        for (var d = 5; d <= 7; d++)
          plantao('p$d', DateTime(2026, 10, d, 7), DateTime(2026, 10, d, 19)),
      ];
      final alertas = ConflictDetector.analisarSemana(
        plantoes: ps,
        contratos: [c],
        ref: DateTime(2026, 10, 6),
      );
      expect(alertas.any((a) => a.tipo == TipoAlerta.limiteContrato), isTrue);
    });
  });

  group('Bateria Humana', () {
    test('semana sem plantões = 100% descansado', () {
      final b = BatteryCalculator.daSemana([], DateTime(2026, 10, 6));
      expect(b.percentual, 100);
      expect(b.status, StatusBateria.descansado);
    });

    test('acima de 60h semanais fica vermelha (exausto, ≤ 20%)', () {
      final ps = [
        for (var d = 5; d <= 10; d++)
          plantao('p$d', DateTime(2026, 10, d, 7), DateTime(2026, 10, d, 19)),
      ]; // 72h
      final b = BatteryCalculator.daSemana(ps, DateTime(2026, 10, 6));
      expect(b.horasSemana, 72);
      expect(b.acimaDoLimite, isTrue);
      expect(b.carga, lessThanOrEqualTo(20));
      expect(b.status, StatusBateria.exausto);
    });

    test('mesmas horas descarregam mais com noites e pouco descanso', () {
      final diurnos = [
        plantao('a', DateTime(2026, 10, 5, 7), DateTime(2026, 10, 5, 19)),
        plantao('b', DateTime(2026, 10, 8, 7), DateTime(2026, 10, 8, 19)),
      ];
      final noturnosColados = [
        plantao('a', DateTime(2026, 10, 5, 19), DateTime(2026, 10, 6, 7)),
        plantao('b', DateTime(2026, 10, 6, 13), DateTime(2026, 10, 7, 1)),
      ];
      final d = BatteryCalculator.daSemana(diurnos, DateTime(2026, 10, 6));
      final n = BatteryCalculator.daSemana(
        noturnosColados,
        DateTime(2026, 10, 6),
      );
      expect(d.horasSemana, n.horasSemana);
      expect(n.carga, lessThan(d.carga));
      expect(n.descansosCurtos, 1);
    });
  });

  group('Previsão de exaustão e estatísticas', () {
    test('escala futura acima de 60h gera probabilidade alta', () {
      final agora = DateTime(2026, 10, 1, 8); // quinta-feira
      final ps = [
        for (var d = 5; d <= 10; d++)
          plantao('f$d', DateTime(2026, 10, d, 7), DateTime(2026, 10, d, 19)),
      ];
      final prev = ExhaustionForecast.prever(ps, agora);
      expect(prev.semanas, hasLength(2));
      expect(prev.semanas[0].probabilidade, lessThan(0.1));
      expect(prev.semanas[1].horasAgendadas, 72);
      expect(prev.semanas[1].probabilidade, greaterThan(0.9));
      expect(prev.probabilidade, greaterThan(0.9));
    });

    test('estatísticas mensais por vínculo e remuneração', () {
      final c = Contrato(
        id: 'c1',
        instituicao: 'Hospital A',
        cargaHorariaSemanal: 40,
        limiteSemanal: 60,
        remuneracao: 100,
        tipoRemuneracao: TipoRemuneracao.porHora,
        updatedAt: DateTime.utc(2026),
      );
      final ps = [
        plantao('a', DateTime(2026, 10, 1, 7), DateTime(2026, 10, 1, 19)),
        plantao('b', DateTime(2026, 10, 31, 19), DateTime(2026, 11, 1, 7)),
      ];
      final est = EstatisticasMensais.calcular(
        todos: ps,
        contratos: [c],
        mes: DateTime(2026, 10),
        agora: DateTime(2026, 11, 2),
      );
      expect(est.plantoes, hasLength(2));
      expect(est.horas, 17); // 12h + 5h até a meia-noite de 31/10
      expect(est.porContrato.single.remuneracaoEstimada, 1700);
      expect(est.dentroDoLimite, isTrue);
    });
  });
}
