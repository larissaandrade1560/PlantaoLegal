import 'dart:async';

import '../../domain/entities/contrato.dart';
import '../../domain/entities/plantao.dart';
import '../../domain/repositories/jornada_repository.dart';
import '../local/local_store.dart';
import '../sync/sync_queue.dart';

const kColecaoContratos = 'contratos';
const kColecaoPlantoes = 'plantoes';

/// Implementação offline-first do [JornadaRepository].
///
/// A fonte da verdade da interface é o armazenamento local. Cada escrita:
/// 1. grava localmente (o app funciona sem rede);
/// 2. enfileira a operação na [SyncQueue];
/// 3. avisa o [onEscrita] para que o serviço de sincronização tente enviar
///    (o envio só ocorre com Wi-Fi).
class LocalFirstJornadaRepository implements JornadaRepository {
  LocalFirstJornadaRepository({
    required LocalStore store,
    required String uid,
    required SyncQueue fila,
    void Function()? onEscrita,
  }) : _store = store,
       _fila = fila,
       _onEscrita = onEscrita,
       _chaveContratos = 'u_${uid}_contratos',
       _chavePlantoes = 'u_${uid}_plantoes';

  final LocalStore _store;
  final SyncQueue _fila;
  final void Function()? _onEscrita;
  final String _chaveContratos;
  final String _chavePlantoes;
  final _controller = StreamController<void>.broadcast();

  @override
  Stream<void> get mudancas => _controller.stream;

  @override
  List<Contrato> contratos({bool incluirExcluidos = false}) {
    final lista = _store
        .lerLista(_chaveContratos)
        .map(Contrato.fromMap)
        .where((c) => incluirExcluidos || !c.deleted)
        .toList();
    lista.sort(
      (a, b) =>
          a.instituicao.toLowerCase().compareTo(b.instituicao.toLowerCase()),
    );
    return lista;
  }

  @override
  List<Plantao> plantoes({bool incluirExcluidos = false}) {
    final lista = _store
        .lerLista(_chavePlantoes)
        .map(Plantao.fromMap)
        .where((p) => incluirExcluidos || !p.deleted)
        .toList();
    lista.sort((a, b) => b.inicio.compareTo(a.inicio));
    return lista;
  }

  @override
  Future<void> salvarContrato(Contrato contrato) async {
    final c = contrato.copyWith(updatedAt: DateTime.now().toUtc());
    await _upsertLocal(_chaveContratos, c.toMap());
    await _fila.enfileirar(kColecaoContratos, c.id, c.toMap());
    _notificar();
  }

  @override
  Future<void> excluirContrato(String id) async {
    final atual = contratos(incluirExcluidos: true)
        .where((c) => c.id == id)
        .firstOrNull;
    if (atual == null) return;
    await salvarContrato(atual.copyWith(deleted: true));
    // Os plantões do vínculo excluído também são excluídos (integridade).
    for (final p in plantoes().where((p) => p.contratoId == id)) {
      await excluirPlantao(p.id);
    }
  }

  @override
  Future<void> salvarPlantao(Plantao plantao) async {
    final p = plantao.copyWith(updatedAt: DateTime.now().toUtc());
    await _upsertLocal(_chavePlantoes, p.toMap());
    await _fila.enfileirar(kColecaoPlantoes, p.id, p.toMap());
    _notificar();
  }

  @override
  Future<void> excluirPlantao(String id) async {
    final atual = plantoes(incluirExcluidos: true)
        .where((p) => p.id == id)
        .firstOrNull;
    if (atual == null) return;
    await salvarPlantao(atual.copyWith(deleted: true));
  }

  /// Mescla dados vindos da nuvem (estratégia "última escrita vence").
  /// Itens com operação local pendente são preservados, pois são mais novos.
  Future<void> aplicarRemoto(
    String colecao,
    List<Map<String, dynamic>> remotos,
  ) async {
    final chave = colecao == kColecaoContratos
        ? _chaveContratos
        : _chavePlantoes;
    final locais = {
      for (final m in _store.lerLista(chave)) m['id'] as String: m,
    };
    var mudou = false;
    for (final r in remotos) {
      final id = r['id'] as String?;
      if (id == null || _fila.contem(colecao, id)) continue;
      final local = locais[id];
      final rUpd = (r['updatedAt'] as num?)?.toInt() ?? 0;
      final lUpd = (local?['updatedAt'] as num?)?.toInt() ?? -1;
      if (rUpd > lUpd) {
        locais[id] = r;
        mudou = true;
      }
    }
    if (mudou) {
      await _store.gravarLista(chave, locais.values.toList());
      _controller.add(null);
    }
  }

  Future<void> _upsertLocal(String chave, Map<String, dynamic> item) async {
    final lista = _store.lerLista(chave)
      ..removeWhere((m) => m['id'] == item['id']);
    lista.add(item);
    await _store.gravarLista(chave, lista);
  }

  void _notificar() {
    _controller.add(null);
    _onEscrita?.call();
  }

  void dispose() => _controller.close();
}
