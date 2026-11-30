import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../domain/entities/app_user.dart';
import '../../domain/entities/plantao.dart';
import '../../domain/repositories/auth_repository.dart';
import '../local/local_store.dart';

/// Autenticação com Firebase Authentication (e-mail e senha).
///
/// O perfil (nome e profissão) é gravado em `users/{uid}` no Firestore e
/// também em cache local, para que o app abra sem rede.
class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, this._db, this._store);

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;
  final LocalStore _store;

  String _chavePerfil(String uid) => 'u_${uid}_perfil';

  @override
  bool get disponivel => true;

  AppUser _mapear(User u) {
    final cache = _store.lerMapa(_chavePerfil(u.uid));
    if (cache != null) return AppUser.fromMap(cache);
    return AppUser(uid: u.uid, email: u.email ?? '', nome: u.displayName ?? '');
  }

  @override
  AppUser? get usuarioAtual {
    final u = _auth.currentUser;
    return u == null ? null : _mapear(u);
  }

  @override
  Stream<AppUser?> authStateChanges() =>
      _auth.authStateChanges().map((u) => u == null ? null : _mapear(u));

  @override
  Future<AppUser> entrar({required String email, required String senha}) async {
    try {
      final cred = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: senha,
      );
      final u = cred.user!;
      await _carregarPerfil(u);
      return _mapear(u);
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(traduzirErro(e.code));
    }
  }

  @override
  Future<AppUser> cadastrar({
    required String nome,
    required String email,
    required String senha,
    required TipoAtividade profissao,
  }) async {
    try {
      final cred = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: senha,
      );
      final u = cred.user!;
      final perfil = AppUser(
        uid: u.uid,
        email: u.email ?? email.trim(),
        nome: nome.trim(),
        profissao: profissao,
      );
      await _store.gravarMapa(_chavePerfil(u.uid), perfil.toMap());
      await u.updateDisplayName(nome.trim());
      // Não bloqueia o cadastro se o Firestore estiver lento/indisponível.
      unawaited(
        _db
            .collection('users')
            .doc(u.uid)
            .set({...perfil.toMap(), 'createdAt': FieldValue.serverTimestamp()})
            .catchError((_) {}),
      );
      return perfil;
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(traduzirErro(e.code));
    }
  }

  Future<void> _carregarPerfil(User u) async {
    try {
      final doc = await _db
          .collection('users')
          .doc(u.uid)
          .get()
          .timeout(const Duration(seconds: 8));
      final data = doc.data();
      if (data != null) {
        await _store.gravarMapa(_chavePerfil(u.uid), {
          ...AppUser(uid: u.uid, email: u.email ?? '').toMap(),
          ...data..remove('createdAt'),
          'uid': u.uid,
        });
      }
    } catch (_) {
      // Sem rede: segue com o cache local / displayName.
    }
  }

  @override
  Future<void> recuperarSenha(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      throw AuthFailure(traduzirErro(e.code));
    }
  }

  @override
  Future<void> sair() => _auth.signOut();

  static String traduzirErro(String code) {
    switch (code) {
      case 'invalid-email':
        return 'E-mail inválido.';
      case 'user-disabled':
        return 'Esta conta foi desativada.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
      case 'INVALID_LOGIN_CREDENTIALS':
        return 'E-mail ou senha incorretos.';
      case 'email-already-in-use':
        return 'Já existe uma conta com este e-mail.';
      case 'weak-password':
        return 'Senha fraca: use ao menos 6 caracteres.';
      case 'network-request-failed':
        return 'Sem conexão com a internet. Verifique a rede e tente '
            'novamente. Seus plantões continuam salvos no aparelho.';
      case 'too-many-requests':
        return 'Muitas tentativas. Aguarde alguns minutos.';
      case 'operation-not-allowed':
        return 'Login por e-mail/senha não está ativado no Firebase.';
      default:
        return 'Não foi possível concluir ($code).';
    }
  }
}

/// Usado quando o Firebase não pôde ser inicializado.
class AuthIndisponivel implements AuthRepository {
  const AuthIndisponivel();

  static const _msg =
      'Firebase não inicializado. Verifique a configuração e a conexão.';

  @override
  bool get disponivel => false;
  @override
  AppUser? get usuarioAtual => null;
  @override
  Stream<AppUser?> authStateChanges() => Stream.value(null);
  @override
  Future<AppUser> entrar({required String email, required String senha}) =>
      Future.error(const AuthFailure(_msg));
  @override
  Future<AppUser> cadastrar({
    required String nome,
    required String email,
    required String senha,
    required TipoAtividade profissao,
  }) => Future.error(const AuthFailure(_msg));
  @override
  Future<void> recuperarSenha(String email) =>
      Future.error(const AuthFailure(_msg));
  @override
  Future<void> sair() async {}
}
