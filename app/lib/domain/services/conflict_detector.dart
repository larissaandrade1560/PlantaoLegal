import '../../core/utils/date_utils.dart';
import '../entities/contrato.dart';
import '../entities/plantao.dart';
import 'workload_calculator.dart';

enum Severidade { aviso, critico }

enum TipoAlerta {
  sobreposicao,
  descansoInsuficiente,
  jornadaLonga,
  jornadaIlegal,
  limiteSemanal,
  limiteContrato,
  semDescansoSemanal,
}

/// Alerta de conflito de escala ou de jornada insegura/ilegal.
class Alerta {
  const Alerta({
    required this.tipo,
    required this.severidade,
    required this.titulo,
    required this.mensagem,
    this.plantaoIds = const [],
  });

  final TipoAlerta tipo;
  final Severidade severidade;
  final String titulo;
  final String mensagem;
  final List<String> plantaoIds;

  bool get bloqueante => tipo == TipoAlerta.sobreposicao;
}

/// Detecta automaticamente conflitos de escala e jornadas inseguras.
class ConflictDetector {
  const ConflictDetector._();

  /// Analisa todos os plantões da semana que contém [ref].
  static List<Alerta> analisarSemana({
    required Iterable<Plantao> plantoes,
    required Iterable<Contrato> contratos,
    required DateTime ref,
  }) {
    final ini = inicioDaSemana(ref);
    final fim = fimDaSemana(ref);
    final todos = WorkloadCalculator.ativos(plantoes).toList()
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    final semana = WorkloadCalculator.doIntervalo(todos, ini, fim);
    final alertas = <Alerta>[
      ...sobreposicoes(semana),
      ...descansos(todos, semana),
      ...jornadas(semana),
    ];

    final horas = WorkloadCalculator.horasNoIntervalo(semana, ini, fim);
    if (horas > kLimiteSemanalHoras) {
      alertas.add(
        Alerta(
          tipo: TipoAlerta.limiteSemanal,
          severidade: Severidade.critico,
          titulo: 'Risco de fadiga',
          mensagem:
              '${formatarHorasCurto(horas)} nesta semana, acima do limite '
              'seguro de 60h (NR-17 / OMS).',
        ),
      );
    }

    for (final c in contratos.where((c) => !c.deleted)) {
      final h = WorkloadCalculator.horasNoIntervalo(
        semana.where((p) => p.contratoId == c.id),
        ini,
        fim,
      );
      if (h > c.limiteSemanal) {
        alertas.add(
          Alerta(
            tipo: TipoAlerta.limiteContrato,
            severidade: Severidade.aviso,
            titulo: 'Limite do vínculo excedido',
            mensagem:
                '${c.instituicao}: ${formatarHorasCurto(h)} de '
                '${formatarHorasCurto(c.limiteSemanal)} permitidas.',
          ),
        );
      }
    }

    // Repouso semanal remunerado (CLT, art. 67): 7 dias seguidos com plantão.
    final janela = WorkloadCalculator.doIntervalo(
      todos,
      DateTime(ini.year, ini.month, ini.day - 6),
      fim,
    );
    if (WorkloadCalculator.maiorSequenciaDeDias(janela) >= 7) {
      alertas.add(
        const Alerta(
          tipo: TipoAlerta.semDescansoSemanal,
          severidade: Severidade.aviso,
          titulo: 'Sem descanso semanal',
          mensagem:
              '7 ou mais dias seguidos com plantão, sem as 24h de repouso '
              'semanal (CLT, art. 67).',
        ),
      );
    }
    return alertas;
  }

  /// Alertas que envolvem um plantão [novo] em relação aos [existentes].
  /// Usado no formulário antes de salvar.
  static List<Alerta> validarNovo(Plantao novo, Iterable<Plantao> existentes) {
    final outros = WorkloadCalculator.ativos(existentes)
        .where((p) => p.id != novo.id)
        .toList();
    final todos = [...outros, novo]
      ..sort((a, b) => a.inicio.compareTo(b.inicio));
    return [
      ...sobreposicoes(todos),
      ...descansos(todos, [novo]),
      ...jornadas([novo]),
    ].where((a) => a.plantaoIds.contains(novo.id)).toList();
  }

  static List<Alerta> sobreposicoes(List<Plantao> ordenados) {
    final res = <Alerta>[];
    for (var i = 0; i < ordenados.length; i++) {
      for (var j = i + 1; j < ordenados.length; j++) {
        final a = ordenados[i];
        final b = ordenados[j];
        if (!b.inicio.isBefore(a.fim)) break; // ordenado por início
        if (a.sobrepoe(b)) {
          res.add(
            Alerta(
              tipo: TipoAlerta.sobreposicao,
              severidade: Severidade.critico,
              titulo: 'Plantões sobrepostos',
              mensagem:
                  'Conflito de escala: dois plantões ocupam o mesmo horário '
                  '(${_dia(a.inicioLocal)} e ${_dia(b.inicioLocal)}).',
              plantaoIds: [a.id, b.id],
            ),
          );
        }
      }
    }
    return res;
  }

  static List<Alerta> descansos(
    List<Plantao> todosOrdenados,
    List<Plantao> alvo,
  ) {
    final ids = alvo.map((p) => p.id).toSet();
    final res = <Alerta>[];
    for (var i = 1; i < todosOrdenados.length; i++) {
      final ant = todosOrdenados[i - 1];
      final atual = todosOrdenados[i];
      if (!ids.contains(ant.id) && !ids.contains(atual.id)) continue;
      final gap = atual.inicio.difference(ant.fim).inMinutes / 60;
      if (gap >= 0 && gap < kDescansoMinimoHoras) {
        res.add(
          Alerta(
            tipo: TipoAlerta.descansoInsuficiente,
            severidade: Severidade.aviso,
            titulo: 'Descanso insuficiente',
            mensagem:
                'Apenas ${formatarHoras(gap)} de descanso antes do plantão '
                'de ${_dia(atual.inicioLocal)} (mínimo 11h, CLT art. 66).',
            plantaoIds: [ant.id, atual.id],
          ),
        );
      }
    }
    return res;
  }

  static List<Alerta> jornadas(Iterable<Plantao> plantoes) {
    final res = <Alerta>[];
    for (final p in plantoes) {
      if (p.horas > 24) {
        res.add(
          Alerta(
            tipo: TipoAlerta.jornadaIlegal,
            severidade: Severidade.critico,
            titulo: 'Jornada potencialmente ilegal',
            mensagem:
                'Plantão de ${formatarHoras(p.horas)} em '
                '${_dia(p.inicioLocal)}: acima de 24h ininterruptas.',
            plantaoIds: [p.id],
          ),
        );
      } else if (p.horas > 12) {
        res.add(
          Alerta(
            tipo: TipoAlerta.jornadaLonga,
            severidade: Severidade.aviso,
            titulo: 'Jornada longa',
            mensagem:
                'Plantão de ${formatarHoras(p.horas)} em '
                '${_dia(p.inicioLocal)}: acima de 12h, risco de fadiga.',
            plantaoIds: [p.id],
          ),
        );
      }
    }
    return res;
  }

  static String _dia(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}
