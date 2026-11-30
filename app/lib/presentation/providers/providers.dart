import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/crypto/report_cipher.dart';
import '../../data/local/local_store.dart';
import '../../data/remote/remote_data_source.dart';
import '../../data/repositories/firebase_auth_repository.dart';
import '../../data/repositories/local_first_jornada_repository.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/report_service.dart';
import '../../data/sync/connectivity_service.dart';
import '../../data/sync/sync_queue.dart';
import '../../data/sync/sync_service.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/contrato.dart';
import '../../domain/entities/plantao.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/services/battery_calculator.dart';
import '../../domain/services/conflict_detector.dart';
import '../../domain/services/exhaustion_forecast.dart';
import '../../domain/services/monthly_stats.dart';

// ---------------------------------------------------------------------------
// Infraestrutura (sobrescrita em main.dart e nos testes).
// ---------------------------------------------------------------------------

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('Sobrescreva em main()'),
);

final localStoreProvider = Provider<LocalStore>(
  (ref) => LocalStore(ref.watch(sharedPreferencesProvider)),
);

final firestoreProvider = Provider<FirebaseFirestore?>((ref) => null);

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => const AuthIndisponivel(),
);

final connectivityServiceProvider = Provider<ConnectivityService>(
  (ref) => ConnectivityPlusService(),
);

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => const NoopNotificationService(),
);

final reportCipherProvider = Provider<ReportCipher>(
  (ref) => ReportCipher(SecureReportKeyStore()),
);

final reportServiceProvider = Provider<ReportService>(
  (ref) => const ReportService(),
);

/// Relógio injetável (testes usam uma data fixa).
final relogioProvider = Provider<DateTime Function()>((ref) => DateTime.now);

// ---------------------------------------------------------------------------
// Autenticação e sessão.
// ---------------------------------------------------------------------------

final authStateProvider = StreamProvider<AppUser?>(
  (ref) => ref.watch(authRepositoryProvider).authStateChanges(),
);

/// Tudo o que pertence ao usuário logado: repositório local, fila e sync.
class Sessao {
  const Sessao({
    required this.usuario,
    required this.repositorio,
    required this.fila,
    required this.sync,
  });

  final AppUser usuario;
  final LocalFirstJornadaRepository repositorio;
  final SyncQueue fila;
  final SyncService sync;
}

/// Instituição informada no cadastro, aguardando a criação da sessão.
const kContratoInicialPendente = 'contrato_inicial_pendente';

final sessaoProvider = Provider<Sessao?>((ref) {
  // Reconstrói a sessão apenas quando o UID muda (login/logout).
  final uid = ref.watch(authStateProvider.select((s) => s.value?.uid));
  if (uid == null) return null;
  final usuario = ref.read(authStateProvider).value!;
  final store = ref.watch(localStoreProvider);
  final fila = SyncQueue(store, usuario.uid);
  SyncService? sync;
  final repo = LocalFirstJornadaRepository(
    store: store,
    uid: usuario.uid,
    fila: fila,
    onEscrita: () => sync?.aoEscrever(),
  );
  final fs = ref.watch(firestoreProvider);
  sync = SyncService(
    fila: fila,
    repositorio: repo,
    conectividade: ref.watch(connectivityServiceProvider),
    remoto: fs == null ? null : FirestoreRemoteDataSource(fs, usuario.uid),
  );
  unawaited(sync.iniciar());

  // Vínculo informado no cadastro: cria o primeiro contrato.
  final inicial = store.lerTexto(kContratoInicialPendente);
  if (inicial != null &&
      inicial.trim().isNotEmpty &&
      repo.contratos().isEmpty) {
    unawaited(
      repo
          .salvarContrato(
            Contrato(
              id: 'c${DateTime.now().microsecondsSinceEpoch}',
              instituicao: inicial.trim(),
              cargo: usuario.profissao.label,
              cargaHorariaSemanal: 40,
              limiteSemanal: 60,
              remuneracao: 0,
              tipoRemuneracao: TipoRemuneracao.porHora,
              updatedAt: DateTime.now().toUtc(),
            ),
          )
          .then((_) => store.remover(kContratoInicialPendente)),
    );
  }

  ref.onDispose(() {
    sync?.dispose();
    repo.dispose();
  });
  return Sessao(usuario: usuario, repositorio: repo, fila: fila, sync: sync);
});

final syncStatusProvider = Provider<ValueListenable<SyncStatus>?>(
  (ref) => ref.watch(sessaoProvider)?.sync.status,
);

// ---------------------------------------------------------------------------
// Estado da jornada (contratos + plantões) — Riverpod Notifier.
// ---------------------------------------------------------------------------

@immutable
class JornadaState {
  const JornadaState({required this.contratos, required this.plantoes});
  static const vazio = JornadaState(contratos: [], plantoes: []);

  final List<Contrato> contratos;
  final List<Plantao> plantoes;

  Contrato? contrato(String id) =>
      contratos.where((c) => c.id == id).firstOrNull;
}

class JornadaNotifier extends Notifier<JornadaState> {
  @override
  JornadaState build() {
    final sessao = ref.watch(sessaoProvider);
    if (sessao == null) return JornadaState.vazio;
    final sub = sessao.repositorio.mudancas.listen((_) {
      state = _ler(sessao);
    });
    ref.onDispose(sub.cancel);
    return _ler(sessao);
  }

  JornadaState _ler(Sessao s) => JornadaState(
    contratos: s.repositorio.contratos(),
    plantoes: s.repositorio.plantoes(),
  );

  Sessao get _sessao {
    final s = ref.read(sessaoProvider);
    if (s == null) throw StateError('Nenhum usuário logado.');
    return s;
  }

  Future<void> _aplicar(Future<void> Function(Sessao s) acao) async {
    final s = _sessao;
    await acao(s);
    state = _ler(s);
  }

  Future<void> salvarPlantao(Plantao p) =>
      _aplicar((s) => s.repositorio.salvarPlantao(p));
  Future<void> excluirPlantao(String id) =>
      _aplicar((s) => s.repositorio.excluirPlantao(id));
  Future<void> salvarContrato(Contrato c) =>
      _aplicar((s) => s.repositorio.salvarContrato(c));
  Future<void> excluirContrato(String id) =>
      _aplicar((s) => s.repositorio.excluirContrato(id));
}

final jornadaProvider = NotifierProvider<JornadaNotifier, JornadaState>(
  JornadaNotifier.new,
);

// ---------------------------------------------------------------------------
// Indicadores derivados (recalculados em tempo real a cada alteração).
// ---------------------------------------------------------------------------

final bateriaSemanaProvider = Provider<Bateria>((ref) {
  final plantoes = ref.watch(jornadaProvider).plantoes;
  return BatteryCalculator.daSemana(plantoes, ref.watch(relogioProvider)());
});

final alertasSemanaProvider = Provider<List<Alerta>>((ref) {
  final j = ref.watch(jornadaProvider);
  return ConflictDetector.analisarSemana(
    plantoes: j.plantoes,
    contratos: j.contratos,
    ref: ref.watch(relogioProvider)(),
  );
});

final previsaoProvider = Provider<PrevisaoExaustao>((ref) {
  final plantoes = ref.watch(jornadaProvider).plantoes;
  return ExhaustionForecast.prever(plantoes, ref.watch(relogioProvider)());
});

final estatisticasMesProvider = Provider.family<EstatisticasMensais, DateTime>((
  ref,
  mes,
) {
  final j = ref.watch(jornadaProvider);
  return EstatisticasMensais.calcular(
    todos: j.plantoes,
    contratos: j.contratos,
    mes: mes,
    agora: ref.watch(relogioProvider)(),
  );
});

// ---------------------------------------------------------------------------
// Estado de navegação.
// ---------------------------------------------------------------------------

class AbaNotifier extends Notifier<int> {
  @override
  int build() => 0;
  void ir(int aba) => state = aba;
}

final abaProvider = NotifierProvider<AbaNotifier, int>(AbaNotifier.new);

class MesNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final agora = ref.watch(relogioProvider)();
    return DateTime(agora.year, agora.month);
  }

  void definir(DateTime mes) => state = DateTime(mes.year, mes.month);
}

final mesSelecionadoProvider = NotifierProvider<MesNotifier, DateTime>(
  MesNotifier.new,
);
