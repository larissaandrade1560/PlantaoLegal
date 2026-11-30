import 'dart:math' as math;

import '../local/local_store.dart';
import '../remote/remote_data_source.dart';

/// Operação pendente de envio para a nuvem.
class SyncOperation {
  SyncOperation({
    required this.colecao,
    required this.docId,
    required this.payload,
    this.tentativas = 0,
    DateTime? proximaTentativa,
    this.ultimoErro,
  }) : proximaTentativa =
           proximaTentativa ?? DateTime.fromMillisecondsSinceEpoch(0);

  final String colecao;
  final String docId;
  final Map<String, dynamic> payload;
  int tentativas;
  DateTime proximaTentativa;
  String? ultimoErro;

  String get chave => '$colecao/$docId';

  Map<String, dynamic> toMap() => {
    'colecao': colecao,
    'docId': docId,
    'payload': payload,
    'tentativas': tentativas,
    'proximaTentativa': proximaTentativa.millisecondsSinceEpoch,
    'ultimoErro': ultimoErro,
  };

  factory SyncOperation.fromMap(Map<String, dynamic> m) => SyncOperation(
    colecao: m['colecao'] as String,
    docId: m['docId'] as String,
    payload: Map<String, dynamic>.from(m['payload'] as Map),
    tentativas: (m['tentativas'] as num?)?.toInt() ?? 0,
    proximaTentativa: DateTime.fromMillisecondsSinceEpoch(
      (m['proximaTentativa'] as num?)?.toInt() ?? 0,
    ),
    ultimoErro: m['ultimoErro'] as String?,
  );
}

class ResultadoSync {
  const ResultadoSync({required this.enviados, required this.falhas});
  final int enviados;
  final int falhas;
}

/// Fila de sincronização resiliente.
///
/// * Persistida localmente: sobrevive ao fechamento do app e à falta de rede.
/// * Coalescente: várias edições do mesmo documento viram uma única operação
///   (a mais recente), evitando tráfego desnecessário.
/// * Backoff exponencial: após falha, a operação só é tentada de novo depois
///   de 5s, 10s, 20s... até no máximo 30 minutos.
/// * Ordem preservada: operações são enviadas na ordem em que foram criadas.
class SyncQueue {
  SyncQueue(this._store, String uid) : _chave = 'u_${uid}_sync_queue';

  final LocalStore _store;
  final String _chave;

  static const Duration backoffBase = Duration(seconds: 5);
  static const Duration backoffMaximo = Duration(minutes: 30);

  List<SyncOperation> get pendentes =>
      _store.lerLista(_chave).map(SyncOperation.fromMap).toList();

  int get tamanho => pendentes.length;

  bool contem(String colecao, String docId) =>
      pendentes.any((o) => o.colecao == colecao && o.docId == docId);

  Future<void> enfileirar(
    String colecao,
    String docId,
    Map<String, dynamic> payload,
  ) async {
    final fila = pendentes
      ..removeWhere((o) => o.colecao == colecao && o.docId == docId);
    fila.add(SyncOperation(colecao: colecao, docId: docId, payload: payload));
    await _salvar(fila);
  }

  static Duration calcularBackoff(int tentativas) {
    final ms = backoffBase.inMilliseconds * math.pow(2, tentativas - 1);
    return Duration(
      milliseconds: math.min(ms.toInt(), backoffMaximo.inMilliseconds),
    );
  }

  /// Envia as operações vencidas. Nunca lança exceção: falhas ficam
  /// registradas na própria operação para nova tentativa.
  Future<ResultadoSync> processar(
    RemoteDataSource remoto, {
    DateTime? agora,
  }) async {
    final instante = agora ?? DateTime.now();
    final fila = pendentes;
    var enviados = 0;
    var falhas = 0;
    final restantes = <SyncOperation>[];
    for (final op in fila) {
      if (op.proximaTentativa.isAfter(instante)) {
        restantes.add(op);
        continue;
      }
      try {
        await remoto.upsert(op.colecao, op.docId, op.payload);
        enviados++;
      } catch (e) {
        falhas++;
        op.tentativas++;
        op.ultimoErro = e.toString();
        op.proximaTentativa = instante.add(calcularBackoff(op.tentativas));
        restantes.add(op);
      }
    }
    // Uma escrita local pode ter enfileirado algo durante o envio: preserva.
    final atuais = pendentes;
    final processadas = {for (final o in fila) o.chave};
    final novas = atuais.where((o) {
      if (!processadas.contains(o.chave)) return true;
      final original = fila.firstWhere((f) => f.chave == o.chave);
      return !_mesmoPayload(original.payload, o.payload);
    });
    final finais = <String, SyncOperation>{
      for (final o in restantes) o.chave: o,
      for (final o in novas) o.chave: o,
    };
    await _salvar(finais.values.toList());
    return ResultadoSync(enviados: enviados, falhas: falhas);
  }

  bool _mesmoPayload(Map<String, dynamic> a, Map<String, dynamic> b) =>
      a['updatedAt'] == b['updatedAt'] && a['deleted'] == b['deleted'];

  Future<void> _salvar(List<SyncOperation> fila) =>
      _store.gravarLista(_chave, fila.map((o) => o.toMap()).toList());
}
