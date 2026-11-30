import 'plantao.dart';

/// Usuário autenticado (trabalhador).
class AppUser {
  const AppUser({
    required this.uid,
    required this.email,
    this.nome = '',
    this.profissao = TipoAtividade.medico,
  });

  final String uid;
  final String email;
  final String nome;
  final TipoAtividade profissao;

  String get primeiroNome {
    final n = nome.trim();
    if (n.isEmpty) return email.split('@').first;
    return n.split(' ').first;
  }

  Map<String, dynamic> toMap() => {
    'uid': uid,
    'email': email,
    'nome': nome,
    'profissao': profissao.name,
  };

  factory AppUser.fromMap(Map<String, dynamic> map) => AppUser(
    uid: map['uid'] as String,
    email: (map['email'] as String?) ?? '',
    nome: (map['nome'] as String?) ?? '',
    profissao: TipoAtividade.fromName(map['profissao'] as String?),
  );
}
