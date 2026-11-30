import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/entities/plantao.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../../providers/providers.dart';
import '../../widgets/activity_chips.dart';
import '../../widgets/common.dart';
import 'validators.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nome = TextEditingController();
  final _email = TextEditingController();
  final _instituicao = TextEditingController();
  final _senha = TextEditingController();
  final _confirmacao = TextEditingController();
  TipoAtividade _profissao = TipoAtividade.medico;
  bool _carregando = false;
  bool _aceite = false;
  String? _erro;

  @override
  void dispose() {
    for (final c in [_nome, _email, _instituicao, _senha, _confirmacao]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cadastrar() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_aceite) {
      setState(
        () => _erro = 'Confirme que você leu o aviso sobre dados de jornada.',
      );
      return;
    }
    setState(() {
      _carregando = true;
      _erro = null;
    });
    final store = ref.read(localStoreProvider);
    final inst = _instituicao.text.trim();
    // Gravado antes do cadastro: a sessão do novo usuário é criada assim que
    // o Firebase confirma a conta e já encontra o vínculo inicial.
    if (inst.isNotEmpty) {
      await store.gravarTexto(kContratoInicialPendente, inst);
    }
    try {
      await ref
          .read(authRepositoryProvider)
          .cadastrar(
            nome: _nome.text,
            email: _email.text,
            senha: _senha.text,
            profissao: _profissao,
          );
      // Reemite o usuário já com o perfil (nome/profissão) em cache.
      ref.invalidate(authStateProvider);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on AuthFailure catch (e) {
      await store.remover(kContratoInicialPendente);
      if (mounted) setState(() => _erro = e.message);
    } catch (e) {
      await store.remover(kContratoInicialPendente);
      if (mounted) setState(() => _erro = 'Não foi possível cadastrar: $e');
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Widget _campo(
    String label,
    TextEditingController c, {
    String? hint,
    Key? key,
    bool senha = false,
    TextInputType? teclado,
    FormFieldValidator<String>? validator,
    IconData? icone,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: AppText.label),
          const SizedBox(height: 6),
          TextFormField(
            key: key,
            controller: c,
            obscureText: senha,
            keyboardType: teclado,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: icone == null ? null : Icon(icone, size: 18),
            ),
            validator: validator,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              label: 'Cadastro',
              title: 'Criar conta',
              onBack: () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _campo(
                            'NOME COMPLETO',
                            _nome,
                            key: const Key('cadastro_nome'),
                            hint: 'Ana Souza',
                            icone: Icons.person_outline,
                            validator: validarNome,
                          ),
                          _campo(
                            'E-MAIL',
                            _email,
                            key: const Key('cadastro_email'),
                            hint: 'voce@hospital.com',
                            teclado: TextInputType.emailAddress,
                            icone: Icons.alternate_email,
                            validator: validarEmail,
                          ),
                          const Text('PROFISSÃO', style: AppText.label),
                          const SizedBox(height: 8),
                          ActivityChips(
                            selecionado: _profissao,
                            onChanged: (t) => setState(() => _profissao = t),
                          ),
                          const SizedBox(height: 14),
                          _campo(
                            'INSTITUIÇÃO PRINCIPAL (OPCIONAL)',
                            _instituicao,
                            hint: 'Hospital São Lucas',
                            icone: Icons.local_hospital_outlined,
                          ),
                          _campo(
                            'SENHA',
                            _senha,
                            key: const Key('cadastro_senha'),
                            senha: true,
                            hint: 'mínimo 6 caracteres',
                            icone: Icons.lock_outline,
                            validator: validarSenha,
                          ),
                          _campo(
                            'CONFIRMAR SENHA',
                            _confirmacao,
                            key: const Key('cadastro_confirmacao'),
                            senha: true,
                            icone: Icons.lock_outline,
                            validator: (v) => v != _senha.text
                                ? 'As senhas não conferem.'
                                : null,
                          ),
                          InkWell(
                            onTap: () => setState(() => _aceite = !_aceite),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Checkbox(
                                  value: _aceite,
                                  onChanged: (v) =>
                                      setState(() => _aceite = v ?? false),
                                ),
                                const Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(top: 12),
                                    child: Text(
                                      'Entendo que meus dados de jornada são '
                                      'confidenciais, ficam no aparelho e só '
                                      'são sincronizados com minha conta via '
                                      'Wi-Fi. Relatórios nunca saem do '
                                      'aparelho sem minha ação.',
                                      style: AppText.small,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (_erro != null) ...[
                            const SizedBox(height: 10),
                            Text(
                              _erro!,
                              style: const TextStyle(
                                color: AppColors.red,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            key: const Key('cadastro_salvar'),
                            onPressed: _carregando ? null : _cadastrar,
                            child: _carregando
                                ? const SizedBox.square(
                                    dimension: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Text('CRIAR CONTA'),
                          ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                            child: const Text('Já tenho conta · Entrar'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
