import '../../core/utils/date_utils.dart';
import '../entities/contrato.dart';
import '../entities/plantao.dart';
import 'battery_calculator.dart';
import 'workload_calculator.dart';

class EstatisticaContrato {
  const EstatisticaContrato({
    required this.contrato,
    required this.horas,
    required this.plantoes,
    required this.remuneracaoEstimada,
  });

  final Contrato contrato;
  final double horas;
  final int plantoes;
  final double remuneracaoEstimada;
}

/// Estatísticas mensais usadas na tela "Mensal", na exportação e no PDF.
class EstatisticasMensais {
  const EstatisticasMensais({
    required this.mes,
    required this.plantoes,
    required this.horas,
    required this.mediaSemanal,
    required this.semanasAcimaDoLimite,
    required this.horasNoturnas,
    required this.maiorPlantao,
    required this.bateriaMedia,
    required this.porContrato,
  });

  final DateTime mes;
  final List<Plantao> plantoes;
  final double horas;
  final double mediaSemanal;
  final int semanasAcimaDoLimite;
  final double horasNoturnas;
  final double maiorPlantao;
  final double bateriaMedia;
  final List<EstatisticaContrato> porContrato;

  double get remuneracaoTotal =>
      porContrato.fold(0, (s, c) => s + c.remuneracaoEstimada);

  bool get dentroDoLimite => semanasAcimaDoLimite == 0;

  static EstatisticasMensais calcular({
    required Iterable<Plantao> todos,
    required Iterable<Contrato> contratos,
    required DateTime mes,
    DateTime? agora,
  }) {
    final ini = inicioDoMes(mes);
    final fim = fimDoMes(mes);
    final doMes = WorkloadCalculator.doIntervalo(todos, ini, fim);
    final horas = WorkloadCalculator.horasNoIntervalo(doMes, ini, fim);

    var acima = 0;
    var semana = inicioDaSemana(ini);
    while (semana.isBefore(fim)) {
      if (WorkloadCalculator.horasNaSemana(todos, semana) >
          kLimiteSemanalHoras) {
        acima++;
      }
      semana = DateTime(semana.year, semana.month, semana.day + 7);
    }

    final porContrato = <EstatisticaContrato>[];
    for (final c in contratos.where((c) => !c.deleted)) {
      final ps = doMes.where((p) => p.contratoId == c.id).toList();
      final h = WorkloadCalculator.horasNoIntervalo(ps, ini, fim);
      porContrato.add(
        EstatisticaContrato(
          contrato: c,
          horas: h,
          plantoes: ps.length,
          remuneracaoEstimada:
              ps.isEmpty && c.tipoRemuneracao != TipoRemuneracao.mensal
              ? 0
              : c.remuneracaoEstimada(horas: h, plantoes: ps.length),
        ),
      );
    }

    return EstatisticasMensais(
      mes: ini,
      plantoes: doMes,
      horas: horas,
      mediaSemanal: horas / (diasNoMes(ini) / 7),
      semanasAcimaDoLimite: acima,
      horasNoturnas: doMes.fold(
        0,
        (s, p) => s + WorkloadCalculator.horasNoturnas(p),
      ),
      maiorPlantao: doMes.fold(0, (m, p) => p.horas > m ? p.horas : m),
      bateriaMedia: BatteryCalculator.mediaDoMes(todos, ini, agora: agora),
      porContrato: porContrato,
    );
  }
}
