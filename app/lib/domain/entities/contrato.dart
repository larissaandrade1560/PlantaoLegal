/// Forma de remuneração de um vínculo empregatício.
enum TipoRemuneracao {
  porHora('Por hora'),
  porPlantao('Por plantão'),
  mensal('Mensal');

  const TipoRemuneracao(this.label);
  final String label;

  static TipoRemuneracao fromName(String? name) => TipoRemuneracao.values
      .firstWhere((t) => t.name == name, orElse: () => TipoRemuneracao.porHora);
}

/// Vínculo empregatício (contrato) do trabalhador.
///
/// Um trabalhador pode ter N contratos (ex.: dois hospitais). Cada plantão
/// pertence a exatamente um contrato, e a "Bateria Humana" soma as horas de
/// todos eles.
class Contrato {
  const Contrato({
    required this.id,
    required this.instituicao,
    required this.cargaHorariaSemanal,
    required this.limiteSemanal,
    required this.remuneracao,
    required this.tipoRemuneracao,
    required this.updatedAt,
    this.cargo = '',
    this.deleted = false,
  });

  final String id;
  final String instituicao;
  final String cargo;

  /// Carga horária contratada por semana (horas).
  final double cargaHorariaSemanal;

  /// Limite semanal definido pelo trabalhador para este vínculo (horas).
  final double limiteSemanal;

  /// Valor da remuneração, interpretado conforme [tipoRemuneracao].
  final double remuneracao;
  final TipoRemuneracao tipoRemuneracao;

  final DateTime updatedAt;

  /// Exclusão lógica: necessária para propagar a exclusão na sincronização.
  final bool deleted;

  /// Valor estimado de [horas] trabalhadas em [plantoes] plantões no mês.
  double remuneracaoEstimada({required double horas, required int plantoes}) {
    switch (tipoRemuneracao) {
      case TipoRemuneracao.porHora:
        return remuneracao * horas;
      case TipoRemuneracao.porPlantao:
        return remuneracao * plantoes;
      case TipoRemuneracao.mensal:
        return remuneracao;
    }
  }

  Contrato copyWith({
    String? instituicao,
    String? cargo,
    double? cargaHorariaSemanal,
    double? limiteSemanal,
    double? remuneracao,
    TipoRemuneracao? tipoRemuneracao,
    DateTime? updatedAt,
    bool? deleted,
  }) {
    return Contrato(
      id: id,
      instituicao: instituicao ?? this.instituicao,
      cargo: cargo ?? this.cargo,
      cargaHorariaSemanal: cargaHorariaSemanal ?? this.cargaHorariaSemanal,
      limiteSemanal: limiteSemanal ?? this.limiteSemanal,
      remuneracao: remuneracao ?? this.remuneracao,
      tipoRemuneracao: tipoRemuneracao ?? this.tipoRemuneracao,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'instituicao': instituicao,
    'cargo': cargo,
    'cargaHorariaSemanal': cargaHorariaSemanal,
    'limiteSemanal': limiteSemanal,
    'remuneracao': remuneracao,
    'tipoRemuneracao': tipoRemuneracao.name,
    'updatedAt': updatedAt.toUtc().millisecondsSinceEpoch,
    'deleted': deleted,
  };

  factory Contrato.fromMap(Map<String, dynamic> map) {
    return Contrato(
      id: map['id'] as String,
      instituicao: (map['instituicao'] as String?) ?? '',
      cargo: (map['cargo'] as String?) ?? '',
      cargaHorariaSemanal: _toDouble(map['cargaHorariaSemanal'], 40),
      limiteSemanal: _toDouble(map['limiteSemanal'], 60),
      remuneracao: _toDouble(map['remuneracao'], 0),
      tipoRemuneracao: TipoRemuneracao.fromName(
        map['tipoRemuneracao'] as String?,
      ),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        (map['updatedAt'] as num?)?.toInt() ?? 0,
        isUtc: true,
      ),
      deleted: (map['deleted'] as bool?) ?? false,
    );
  }
}

double _toDouble(Object? value, double fallback) =>
    value is num ? value.toDouble() : fallback;
