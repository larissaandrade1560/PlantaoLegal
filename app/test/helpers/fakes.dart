import 'dart:async';

import 'package:plantaolegal/data/remote/remote_data_source.dart';
import 'package:plantaolegal/data/sync/connectivity_service.dart';
import 'package:plantaolegal/domain/entities/app_user.dart';
import 'package:plantaolegal/domain/entities/plantao.dart';
import 'package:plantaolegal/domain/repositories/auth_repository.dart';

Plantao plantao(
  String id,
  DateTime inicio,
  DateTime fim, {
  String contrato = 'c1',
}) => Plantao(
  id: id,
  contratoId: contrato,
  inicio: inicio,
  fim: fim,
  tipoAtividade: TipoAtividade.medico,
  updatedAt: DateTime.utc(2026),
);

class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({AppUser? inicial}) : _atual = inicial {
    _controller.add(inicial);
  }

  AppUser? _atual;
  final _controller = StreamController<AppUser?>.broadcast();
  final contas = <String, String>{'ana@hospital.com': '123456'};

  @override
  bool get disponivel => true;

  @override
  AppUser? get usuarioAtual => _atual;

  @override
  Stream<AppUser?> authStateChanges() async* {
    yield _atual;
    yield* _controller.stream;
  }

  void _emitir(AppUser? u) {
    _atual = u;
    _controller.add(u);
  }

  @override
  Future<AppUser> entrar({required String email, required String senha}) async {
    if (contas[email.trim()] != senha) {
      throw const AuthFailure('E-mail ou senha incorretos.');
    }
    final u = AppUser(
      uid: 'uid-${email.hashCode}',
      email: email.trim(),
      nome: 'Ana',
    );
    _emitir(u);
    return u;
  }

  @override
  Future<AppUser> cadastrar({
    required String nome,
    required String email,
    required String senha,
    required TipoAtividade profissao,
  }) async {
    contas[email] = senha;
    final u = AppUser(
      uid: 'uid-${email.hashCode}',
      email: email,
      nome: nome,
      profissao: profissao,
    );
    _emitir(u);
    return u;
  }

  @override
  Future<void> recuperarSenha(String email) async {}

  @override
  Future<void> sair() async => _emitir(null);
}

class FakeConnectivity implements ConnectivityService {
  FakeConnectivity({this.wifi = false});
  bool wifi;
  final _c = StreamController<bool>.broadcast();
  @override
  Future<bool> temWifi() async => wifi;
  @override
  Stream<bool> get wifiStream => _c.stream;
}

class FakeRemote implements RemoteDataSource {
  final docs = <String, Map<String, dynamic>>{};
  int falharProximas = 0;
  int chamadas = 0;

  @override
  Future<void> upsert(
    String colecao,
    String id,
    Map<String, dynamic> dados,
  ) async {
    chamadas++;
    if (falharProximas > 0) {
      falharProximas--;
      throw Exception('sem rede');
    }
    docs['$colecao/$id'] = dados;
  }

  @override
  Future<List<Map<String, dynamic>>> buscarTodos(String colecao) async => docs
      .entries
      .where((e) => e.key.startsWith('$colecao/'))
      .map((e) => e.value)
      .toList();
}
