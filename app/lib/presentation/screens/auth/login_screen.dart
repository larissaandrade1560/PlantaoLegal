import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../providers/providers.dart';
import '../../widgets/shield_logo.dart';
import 'register_screen.dart';
import 'validators.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _senha = TextEditingController();
  bool _carregando = false;
  bool _ocultar = true;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    _senha.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .entrar(email: _email.text, senha: _senha.text);
      // A navegação para o app acontece pelo authStateProvider.
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _erro = e.message);
    } catch (e) {
      if (mounted) setState(() => _erro = 'Não foi possível entrar: $e');
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _recuperar() async {
    final email = _email.text.trim();
    if (validarEmail(email) != null) {
      setState(
        () => _erro = 'Informe seu e-mail acima para recuperar a senha.',
      );
      return;
    }
    try {
      await ref.read(authRepositoryProvider).recuperarSenha(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Enviamos um link de redefinição para $email.')),
      );
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _erro = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final disponivel = ref.watch(authRepositoryProvider).disponivel;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(child: ShieldLogo(size: 150)),
                    const SizedBox(height: 10),
                    const Text(
                      'PLANTÃO LEGAL',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.4,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'O fiscal que impede o excesso de trabalho\nde apagar você.',
                      textAlign: TextAlign.center,
                      style: AppText.small,
                    ),
                    if (!disponivel) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'Firebase não inicializado: autenticação indisponível.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.orange, fontSize: 11),
                      ),
                    ],
                    const SizedBox(height: 32),
                    const Text('E-MAIL', style: AppText.label),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const Key('login_email'),
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        hintText: 'voce@hospital.com',
                        prefixIcon: Icon(Icons.alternate_email, size: 18),
                      ),
                      validator: validarEmail,
                    ),
                    const SizedBox(height: 14),
                    const Text('SENHA', style: AppText.label),
                    const SizedBox(height: 6),
                    TextFormField(
                      key: const Key('login_senha'),
                      controller: _senha,
                      obscureText: _ocultar,
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _entrar(),
                      decoration: InputDecoration(
                        hintText: '••••••',
                        prefixIcon: const Icon(Icons.lock_outline, size: 18),
                        suffixIcon: IconButton(
                          tooltip: _ocultar ? 'Mostrar senha' : 'Ocultar senha',
                          onPressed: () => setState(() => _ocultar = !_ocultar),
                          icon: Icon(
                            _ocultar ? Icons.visibility_off : Icons.visibility,
                            size: 18,
                          ),
                        ),
                      ),
                      validator: (v) => (v == null || v.isEmpty)
                          ? 'Informe sua senha.'
                          : null,
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _carregando ? null : _recuperar,
                        child: const Text('Esqueci minha senha'),
                      ),
                    ),
                    if (_erro != null) ...[
                      Text(
                        _erro!,
                        key: const Key('login_erro'),
                        style: const TextStyle(
                          color: AppColors.red,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 6),
                    FilledButton(
                      key: const Key('login_entrar'),
                      onPressed: _carregando ? null : _entrar,
                      child: _carregando
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('ENTRAR'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      key: const Key('login_criar_conta'),
                      onPressed: _carregando
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const RegisterScreen(),
                              ),
                            ),
                      child: const Text('CRIAR CONTA'),
                    ),
                    const SizedBox(height: 24),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.lock, size: 12, color: AppColors.muted),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Seus plantões ficam no aparelho e só sincronizam via Wi-Fi.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 9,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
