import '../entities/app_user.dart';
import '../entities/plantao.dart';

/// Erro de autenticação já traduzido para o usuário.
class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Contrato da camada de domínio para autenticação. A implementação concreta
/// (Firebase) fica na camada de dados; os testes usam uma implementação falsa.
abstract class AuthRepository {
  bool get disponivel;
  Stream<AppUser?> authStateChanges();
  AppUser? get usuarioAtual;

  Future<AppUser> entrar({required String email, required String senha});

  Future<AppUser> cadastrar({
    required String nome,
    required String email,
    required String senha,
    required TipoAtividade profissao,
  });

  Future<void> recuperarSenha(String email);
  Future<void> sair();
}
