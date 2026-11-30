final _emailRegex = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

String? validarEmail(String? valor) {
  final v = valor?.trim() ?? '';
  if (v.isEmpty) return 'Informe seu e-mail.';
  if (!_emailRegex.hasMatch(v)) return 'E-mail inválido.';
  return null;
}

String? validarSenha(String? valor) {
  final v = valor ?? '';
  if (v.isEmpty) return 'Informe uma senha.';
  if (v.length < 6) return 'A senha deve ter ao menos 6 caracteres.';
  return null;
}

String? validarNome(String? valor) {
  final v = valor?.trim() ?? '';
  if (v.isEmpty) return 'Informe seu nome.';
  if (v.length < 3) return 'Nome muito curto.';
  return null;
}
