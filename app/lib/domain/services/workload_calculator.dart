import '../../core/utils/date_utils.dart';
import '../entities/plantao.dart';

/// Limite semanal seguro adotado pelo app (NR-17 / diretrizes da OMS).
const double kLimiteSemanalHoras = 60;

/// Descanso mínimo entre jornadas (CLT, art. 66).
const double kDescansoMinimoHoras = 11;

/// Cálculos de carga horária. Todas as funções são puras.
class WorkloadCalculator {
  const WorkloadCalculator._();

  static Iterable<Plantao> ativos(Iterable<Plantao> plantoes) =>
      plantoes.where((p) => !p.deleted);

  /// Soma as horas trabalhadas dentro de [de, ate). Plantões que atravessam
  /// a fronteira contam apenas a parte contida no intervalo.
  static double horasNoIntervalo(
    Iterable<Plantao> plantoes,
    DateTime de,
    DateTime ate,
  ) {
    var total = 0.0;
    for (final p in ativos(plantoes)) {
      total += p.horasEntre(de, ate);
    }
    return total;
  }

  static double horasNaSemana(Iterable<Plantao> plantoes, DateTime ref) =>
      horasNoIntervalo(plantoes, inicioDaSemana(ref), fimDaSemana(ref));

  static double horasNoMes(Iterable<Plantao> plantoes, DateTime ref) =>
      horasNoIntervalo(plantoes, inicioDoMes(ref), fimDoMes(ref));

  /// Plantões que têm qualquer parte dentro de [de, ate), ordenados.
  static List<Plantao> doIntervalo(
    Iterable<Plantao> plantoes,
    DateTime de,
    DateTime ate,
  ) {
    final lista = ativos(plantoes)
        .where((p) => p.horasEntre(de, ate) > 0)
        .toList();
    lista.sort((a, b) => a.inicio.compareTo(b.inicio));
    return lista;
  }

  /// Horas noturnas (22h às 5h, horário local — CLT art. 73) do plantão.
  static double horasNoturnas(Plantao p) {
    final ini = p.inicioLocal;
    final fim = p.fimLocal;
    var total = 0.0;
    // Percorre cada noite que pode intersectar o plantão.
    var dia = DateTime(ini.year, ini.month, ini.day - 1);
    while (!dia.isAfter(fim)) {
      final noiteIni = DateTime(dia.year, dia.month, dia.day, 22);
      final noiteFim = DateTime(dia.year, dia.month, dia.day + 1, 5);
      final a = ini.isAfter(noiteIni) ? ini : noiteIni;
      final b = fim.isBefore(noiteFim) ? fim : noiteFim;
      if (b.isAfter(a)) {
        total += b.toUtc().difference(a.toUtc()).inMinutes / 60;
      }
      dia = DateTime(dia.year, dia.month, dia.day + 1);
    }
    return total;
  }

  /// Plantão é considerado noturno quando tem ao menos 3h no período noturno.
  static bool ehNoturno(Plantao p) => horasNoturnas(p) >= 3;

  /// Maior sequência de dias de calendário consecutivos com plantão.
  static int maiorSequenciaDeDias(Iterable<Plantao> plantoes) {
    final dias = ativos(
      plantoes,
    ).map((p) => inicioDoDia(p.inicioLocal)).toSet().toList()..sort();
    var maior = 0;
    var atual = 0;
    DateTime? anterior;
    for (final d in dias) {
      if (anterior != null &&
          DateTime(anterior.year, anterior.month, anterior.day + 1) == d) {
        atual++;
      } else {
        atual = 1;
      }
      if (atual > maior) maior = atual;
      anterior = d;
    }
    return maior;
  }

  /// Intervalos de descanso (em horas) entre plantões consecutivos.
  static List<double> descansosEntreJornadas(Iterable<Plantao> plantoes) {
    final lista = ativos(plantoes).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    final res = <double>[];
    for (var i = 1; i < lista.length; i++) {
      final gap = lista[i].inicio.difference(lista[i - 1].fim).inMinutes / 60;
      if (gap >= 0) res.add(gap);
    }
    return res;
  }
}
