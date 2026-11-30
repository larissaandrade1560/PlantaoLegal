import '../../core/utils/date_utils.dart';
import '../entities/plantao.dart';
import 'workload_calculator.dart';

enum StatusBateria {
  descansado('DESCANSADO'),
  moderado('MODERADO'),
  cansado('CANSADO'),
  exausto('EXAUSTO');

  const StatusBateria(this.label);
  final String label;
}

/// Resultado do cálculo da "Bateria Humana".
class Bateria {
  const Bateria({
    required this.carga,
    required this.horasSemana,
    required this.horasNoturnas,
    required this.maiorSequencia,
    required this.descansosCurtos,
    required this.penalidades,
  });

  /// 0 a 100. 100 = descansado, 20 = exausto.
  final double carga;
  final double horasSemana;
  final double horasNoturnas;
  final int maiorSequencia;
  final int descansosCurtos;

  /// Detalhamento de quanto cada fator descarregou a bateria (em pontos).
  final Map<String, double> penalidades;

  int get percentual => carga.round();

  /// Acima de 60h semanais a bateria fica vermelha (regra do estudo de caso).
  bool get acimaDoLimite => horasSemana > kLimiteSemanalHoras;

  StatusBateria get status {
    if (acimaDoLimite || carga <= 20) return StatusBateria.exausto;
    if (carga < 40) return StatusBateria.cansado;
    if (carga < 70) return StatusBateria.moderado;
    return StatusBateria.descansado;
  }
}

/// Calcula a "Bateria Humana" considerando não só as horas trabalhadas, mas
/// também plantões noturnos, plantões consecutivos, descanso entre jornadas e
/// jornadas longas.
class BatteryCalculator {
  const BatteryCalculator._();

  /// Pesos do modelo (pontos de bateria descarregados).
  static const double pesoHoras = 65; // 60h consomem 65 pontos
  static const double pesoHoraNoturna = 0.6;
  static const double pesoDiaConsecutivo = 5; // a partir do 3º dia seguido
  static const double pesoHoraSemDescanso = 1.5; // por hora abaixo de 11h
  static const double pesoHoraAlemDe12 = 1.5; // por hora além de 12h

  /// Bateria da semana (segunda a domingo) que contém [ref].
  static Bateria daSemana(Iterable<Plantao> todos, DateTime ref) {
    final ini = inicioDaSemana(ref);
    final fim = fimDaSemana(ref);
    final ativos = WorkloadCalculator.ativos(todos).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    final daSemana = WorkloadCalculator.doIntervalo(ativos, ini, fim);

    final horas = WorkloadCalculator.horasNoIntervalo(daSemana, ini, fim);
    final noturnas = daSemana.fold<double>(
      0,
      (s, p) => s + WorkloadCalculator.horasNoturnas(p),
    );
    final sequencia = WorkloadCalculator.maiorSequenciaDeDias(daSemana);

    // Descanso: inclui o último plantão anterior à semana, pois um plantão
    // de domingo à noite afeta a segunda-feira.
    final anteriores = ativos.where((p) => !p.fim.isAfter(ini.toUtc()));
    final considerados = [
      if (anteriores.isNotEmpty) anteriores.last,
      ...daSemana,
    ];
    final descansos = WorkloadCalculator.descansosEntreJornadas(considerados);
    final curtos = descansos.where((g) => g < kDescansoMinimoHoras).toList();

    final pHoras = horas / kLimiteSemanalHoras * pesoHoras;
    final pNoturno = noturnas * pesoHoraNoturna;
    final pSequencia = (sequencia - 2).clamp(0, 7) * pesoDiaConsecutivo;
    final pDescanso = curtos.fold<double>(
      0,
      (s, g) => s + (kDescansoMinimoHoras - g) * pesoHoraSemDescanso,
    );
    final pLongas = daSemana.fold<double>(
      0,
      (s, p) => s + ((p.horas - 12).clamp(0, 48) * pesoHoraAlemDe12),
    );

    var carga = 100 - (pHoras + pNoturno + pSequencia + pDescanso + pLongas);
    carga = carga.clamp(0, 100).toDouble();
    if (horas > kLimiteSemanalHoras && carga > 20) carga = 20;

    return Bateria(
      carga: carga,
      horasSemana: horas,
      horasNoturnas: noturnas,
      maiorSequencia: sequencia,
      descansosCurtos: curtos.length,
      penalidades: {
        'Horas trabalhadas': pHoras,
        'Plantões noturnos': pNoturno,
        'Dias consecutivos': pSequencia,
        'Descanso < 11h': pDescanso,
        'Jornadas > 12h': pLongas,
      },
    );
  }

  /// Média das baterias semanais das semanas que tocam o mês de [ref]
  /// (apenas semanas já iniciadas até [agora]).
  static double mediaDoMes(
    Iterable<Plantao> todos,
    DateTime ref, {
    DateTime? agora,
  }) {
    final limite = agora ?? DateTime.now();
    final ini = inicioDoMes(ref);
    final fim = fimDoMes(ref);
    final cargas = <double>[];
    var semana = inicioDaSemana(ini);
    while (semana.isBefore(fim) && !semana.isAfter(limite)) {
      cargas.add(daSemana(todos, semana).carga);
      semana = DateTime(semana.year, semana.month, semana.day + 7);
    }
    if (cargas.isEmpty) return 100;
    return cargas.reduce((a, b) => a + b) / cargas.length;
  }
}
