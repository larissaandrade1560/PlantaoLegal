import 'dart:async';

import 'package:flutter/foundation.dart';

import '../remote/remote_data_source.dart';
import '../repositories/local_first_jornada_repository.dart';
import 'connectivity_service.dart';
import 'sync_queue.dart';

/// Estado observável da sincronização (exibido no cabeçalho do app).
@immutable
class SyncStatus {
  const SyncStatus({
    this.wifi = false,
    this.sincronizando = false,
    this.pendentes = 0,
    this.ultimaSync,
    this.ultimoErro,
    this.remotoDisponivel = true,
  });

  final bool wifi;
  final bool sincronizando;
  final int pendentes;
  final DateTime? ultimaSync;
  final String? ultimoErro;
  final bool remotoDisponivel;

  SyncStatus copyWith({
    bool? wifi,
    bool? sincronizando,
    int? pendentes,
    DateTime? ultimaSync,
    String? ultimoErro,
    bool limparErro = false,
  }) => SyncStatus(
    wifi: wifi ?? this.wifi,
    sincronizando: sincronizando ?? this.sincronizando,
    pendentes: pendentes ?? this.pendentes,
    ultimaSync: ultimaSync ?? this.ultimaSync,
    ultimoErro: limparErro ? null : (ultimoErro ?? this.ultimoErro),
    remotoDisponivel: remotoDisponivel,
  );
}

/// Orquestra a sincronização: só envia/baixa dados quando há Wi-Fi.
///
/// * Ao conectar no Wi-Fi: baixa os dados da nuvem (mescla) e envia a fila.
/// * Após cada escrita local: tenta enviar se houver Wi-Fi.
/// * Enquanto houver pendências e Wi-Fi: tenta novamente a cada 30s
///   (respeitando o backoff de cada operação).
class SyncService {
  SyncService({
    required this.fila,
    required this.repositorio,
    required this.conectividade,
    this.remoto,
  }) : status = ValueNotifier(
         SyncStatus(pendentes: fila.tamanho, remotoDisponivel: remoto != null),
       );

  final SyncQueue fila;
  final LocalFirstJornadaRepository repositorio;
  final ConnectivityService conectividade;
  final RemoteDataSource? remoto;
  final ValueNotifier<SyncStatus> status;

  StreamSubscription<bool>? _sub;
  Timer? _timer;
  bool _baixou = false;
  bool _rodando = false;

  Future<void> iniciar() async {
    final wifi = await conectividade.temWifi();
    status.value = status.value.copyWith(wifi: wifi);
    _sub = conectividade.wifiStream.listen((wifi) {
      status.value = status.value.copyWith(wifi: wifi);
      if (wifi) sincronizar();
    });
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (status.value.wifi && fila.tamanho > 0) sincronizar();
    });
    if (wifi) unawaited(sincronizar());
  }

  /// Chamado após escrita local.
  void aoEscrever() {
    status.value = status.value.copyWith(pendentes: fila.tamanho);
    if (status.value.wifi) unawaited(sincronizar());
  }

  Future<void> sincronizar() async {
    final r = remoto;
    if (r == null || _rodando || !status.value.wifi) return;
    _rodando = true;
    status.value = status.value.copyWith(sincronizando: true);
    try {
      // Envia primeiro: as alterações locais são as mais recentes.
      final res = await fila.processar(r);
      if (!_baixou) {
        for (final colecao in [kColecaoContratos, kColecaoPlantoes]) {
          final dados = await r.buscarTodos(colecao);
          await repositorio.aplicarRemoto(colecao, dados);
        }
        _baixou = true;
      }
      status.value = status.value.copyWith(
        sincronizando: false,
        pendentes: fila.tamanho,
        ultimaSync: res.falhas == 0 ? DateTime.now() : null,
        ultimoErro: res.falhas > 0
            ? 'Falha ao enviar ${res.falhas} item(ns)'
            : null,
        limparErro: res.falhas == 0,
      );
    } catch (e) {
      debugPrint('Sincronização falhou: $e');
      status.value = status.value.copyWith(
        sincronizando: false,
        pendentes: fila.tamanho,
        ultimoErro: 'Sem conexão com a nuvem. Tentaremos novamente.',
      );
    } finally {
      _rodando = false;
    }
  }

  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    status.dispose();
  }
}
