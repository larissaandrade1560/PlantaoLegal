/// Tipos de atividade exibidos no formulário (protótipo de alta fidelidade).
enum TipoAtividade {
  medico('Médico'),
  enfermeiro('Enfermeiro'),
  tecnico('Técnico'),
  seguranca('Segurança'),
  motorista('Motorista'),
  bombeiro('Bombeiro');

  const TipoAtividade(this.label);
  final String label;

  static TipoAtividade fromName(String? name) => TipoAtividade.values
      .firstWhere((t) => t.name == name, orElse: () => TipoAtividade.medico);
}

/// Registro de um plantão.
///
/// [inicio] e [fim] são instantes absolutos guardados em UTC. Por isso a
/// duração é sempre `fim - inicio`, imune a horário de verão e a fusos
/// diferentes: um plantão de 19h às 7h dura 12h mesmo que o relógio local
/// tenha sido adiantado ou atrasado durante a noite.
class Plantao {
  Plantao({
    required this.id,
    required this.contratoId,
    required DateTime inicio,
    required DateTime fim,
    required this.tipoAtividade,
    required this.updatedAt,
    this.observacao = '',
    this.deleted = false,
  }) : inicio = inicio.toUtc(),
       fim = fim.toUtc();

  final String id;

  /// Chave estrangeira: o contrato (vínculo) ao qual o plantão pertence.
  final String contratoId;
  final DateTime inicio;
  final DateTime fim;
  final TipoAtividade tipoAtividade;
  final String observacao;
  final DateTime updatedAt;
  final bool deleted;

  Duration get duracao => fim.difference(inicio);
  double get horas => duracao.inMinutes / 60;

  DateTime get inicioLocal => inicio.toLocal();
  DateTime get fimLocal => fim.toLocal();

  /// Verdadeiro quando os intervalos [inicio, fim) se sobrepõem.
  bool sobrepoe(Plantao outro) =>
      inicio.isBefore(outro.fim) && outro.inicio.isBefore(fim);

  /// Horas do plantão contidas no intervalo [de, ate).
  double horasEntre(DateTime de, DateTime ate) {
    final a = inicio.isAfter(de.toUtc()) ? inicio : de.toUtc();
    final b = fim.isBefore(ate.toUtc()) ? fim : ate.toUtc();
    if (!b.isAfter(a)) return 0;
    return b.difference(a).inMinutes / 60;
  }

  Plantao copyWith({
    String? contratoId,
    DateTime? inicio,
    DateTime? fim,
    TipoAtividade? tipoAtividade,
    String? observacao,
    DateTime? updatedAt,
    bool? deleted,
  }) {
    return Plantao(
      id: id,
      contratoId: contratoId ?? this.contratoId,
      inicio: inicio ?? this.inicio,
      fim: fim ?? this.fim,
      tipoAtividade: tipoAtividade ?? this.tipoAtividade,
      observacao: observacao ?? this.observacao,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'contratoId': contratoId,
    'inicio': inicio.millisecondsSinceEpoch,
    'fim': fim.millisecondsSinceEpoch,
    // Offset do fuso no momento do registro: permite reconstruir a hora
    // "de parede" em que o plantão foi registrado, mesmo em outro fuso.
    'fusoMinutos': inicio.toLocal().timeZoneOffset.inMinutes,
    'tipoAtividade': tipoAtividade.name,
    'observacao': observacao,
    'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
    'deleted': deleted,
  };

  factory Plantao.fromMap(Map<String, dynamic> map) {
    DateTime utc(Object? v) =>
        DateTime.fromMillisecondsSinceEpoch((v as num).toInt(), isUtc: true);
    return Plantao(
      id: map['id'] as String,
      contratoId: (map['contratoId'] as String?) ?? '',
      inicio: utc(map['inicio']),
      fim: utc(map['fim']),
      tipoAtividade: TipoAtividade.fromName(map['tipoAtividade'] as String?),
      observacao: (map['observacao'] as String?) ?? '',
      updatedAt: utc(map['updatedAt'] ?? 0),
      deleted: (map['deleted'] as bool?) ?? false,
    );
  }
}
