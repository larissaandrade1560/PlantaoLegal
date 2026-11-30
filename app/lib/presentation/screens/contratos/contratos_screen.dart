import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/contrato.dart';
import '../../../domain/services/workload_calculator.dart';
import '../../providers/providers.dart';
import '../../widgets/activity_chips.dart';
import '../../widgets/common.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

/// CRUD de vínculos empregatícios (contratos) + dashboard individual.
class ContratosScreen extends ConsumerWidget {
  const ContratosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(jornadaProvider);
    final agora = ref.watch(relogioProvider)();
    final ini = inicioDaSemana(agora);
    final fim = fimDaSemana(agora);
    final est = ref.watch(
      estatisticasMesProvider(DateTime(agora.year, agora.month)),
    );
    final total = WorkloadCalculator.horasNoIntervalo(j.plantoes, ini, fim);

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              label: 'Vínculos',
              title: 'Contratos',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                children: [
                  InfoBanner(
                    icon: Icons.battery_charging_full,
                    title: 'Bateria consolidada',
                    text:
                        'A bateria soma as horas de todos os vínculos: '
                        '${formatarHorasCurto(total)} nesta semana.',
                  ),
                  const SectionLabel('Seus vínculos'),
                  if (j.contratos.isEmpty)
                    const Panel(
                      child: Text(
                        'Nenhum vínculo cadastrado ainda.',
                        style: AppText.small,
                      ),
                    ),
                  for (final c in j.contratos)
                    _ContratoCard(
                      contrato: c,
                      horasSemana: WorkloadCalculator.horasNoIntervalo(
                        j.plantoes.where((p) => p.contratoId == c.id),
                        ini,
                        fim,
                      ),
                      remuneracaoMes: est.porContrato
                          .where((e) => e.contrato.id == c.id)
                          .firstOrNull
                          ?.remuneracaoEstimada,
                    ),
                  const SizedBox(height: 10),
                  FilledButton(
                    key: const Key('novo_contrato'),
                    onPressed: () => abrirFormContrato(context),
                    child: const Text('+  NOVO VÍNCULO'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContratoCard extends ConsumerWidget {
  const _ContratoCard({
    required this.contrato,
    required this.horasSemana,
    this.remuneracaoMes,
  });

  final Contrato contrato;
  final double horasSemana;
  final double? remuneracaoMes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final excedeu = horasSemana > contrato.limiteSemanal;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        onTap: () => abrirFormContrato(context, existente: contrato),
        borderColor: excedeu ? AppColors.red : AppColors.border,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        contrato.instituicao,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (contrato.cargo.isNotEmpty)
                        Text(
                          contrato.cargo.toUpperCase(),
                          style: AppText.label.copyWith(fontSize: 8),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Excluir vínculo',
                  visualDensity: VisualDensity.compact,
                  onPressed: () async {
                    final ok = await confirmar(
                      context,
                      titulo: 'Excluir vínculo?',
                      mensagem:
                          'Os plantões de "${contrato.instituicao}" também '
                          'serão excluídos.',
                    );
                    if (ok) {
                      await ref
                          .read(jornadaProvider.notifier)
                          .excluirContrato(contrato.id);
                    }
                  },
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 18,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _mini(
                  'Semana',
                  formatarHorasCurto(horasSemana),
                  excedeu ? AppColors.red : AppColors.orange,
                ),
                _mini(
                  'Limite',
                  formatarHorasCurto(contrato.limiteSemanal),
                  AppColors.text,
                ),
                _mini(
                  'Contratado',
                  formatarHorasCurto(contrato.cargaHorariaSemanal),
                  AppColors.text,
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: contrato.limiteSemanal <= 0
                    ? 0
                    : (horasSemana / contrato.limiteSemanal).clamp(0.0, 1.0),
                minHeight: 3,
                color: excedeu ? AppColors.red : AppColors.blue,
                backgroundColor: AppColors.border,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${_moeda.format(contrato.remuneracao)} '
              '${contrato.tipoRemuneracao.label.toLowerCase()}'
              '${remuneracaoMes != null ? ' · estimado no mês: ${_moeda.format(remuneracaoMes)}' : ''}',
              style: AppText.small,
            ),
          ],
        ),
      ),
    );
  }

  Widget _mini(String l, String v, Color c) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.toUpperCase(), style: AppText.label.copyWith(fontSize: 8)),
        const SizedBox(height: 2),
        Text(
          v,
          style: TextStyle(color: c, fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

Future<void> abrirFormContrato(BuildContext context, {Contrato? existente}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ContratoFormScreen(existente: existente),
    ),
  );
}

class ContratoFormScreen extends ConsumerStatefulWidget {
  const ContratoFormScreen({super.key, this.existente});
  final Contrato? existente;

  @override
  ConsumerState<ContratoFormScreen> createState() => _ContratoFormScreenState();
}

class _ContratoFormScreenState extends ConsumerState<ContratoFormScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _inst;
  late final TextEditingController _cargo;
  late final TextEditingController _carga;
  late final TextEditingController _limite;
  late final TextEditingController _valor;
  late TipoRemuneracao _tipo;

  @override
  void initState() {
    super.initState();
    final c = widget.existente;
    String n(double v) => v == v.roundToDouble()
        ? v.toInt().toString()
        : v.toString().replaceAll('.', ',');
    _inst = TextEditingController(text: c?.instituicao ?? '');
    _cargo = TextEditingController(
      text:
          c?.cargo ?? ref.read(authStateProvider).value?.profissao.label ?? '',
    );
    _carga = TextEditingController(text: n(c?.cargaHorariaSemanal ?? 40));
    _limite = TextEditingController(text: n(c?.limiteSemanal ?? 60));
    _valor = TextEditingController(text: n(c?.remuneracao ?? 0));
    _tipo = c?.tipoRemuneracao ?? TipoRemuneracao.porHora;
  }

  @override
  void dispose() {
    for (final c in [_inst, _cargo, _carga, _limite, _valor]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _num(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

  String? _validarHoras(String? v) {
    final x = _num(v ?? '');
    if (x == null) return 'Número inválido.';
    if (x <= 0 || x > 168) return 'Entre 1 e 168 horas.';
    return null;
  }

  Future<void> _salvar() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final base = widget.existente;
    final c = Contrato(
      id: base?.id ?? 'c${DateTime.now().microsecondsSinceEpoch}',
      instituicao: _inst.text.trim(),
      cargo: _cargo.text.trim(),
      cargaHorariaSemanal: _num(_carga.text)!,
      limiteSemanal: _num(_limite.text)!,
      remuneracao: _num(_valor.text) ?? 0,
      tipoRemuneracao: _tipo,
      updatedAt: DateTime.now().toUtc(),
    );
    await ref.read(jornadaProvider.notifier).salvarContrato(c);
    if (mounted) Navigator.of(context).pop();
  }

  Widget _campo(
    String label,
    TextEditingController c, {
    FormFieldValidator<String>? validator,
    bool numero = false,
    String? sufixo,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: AppText.label),
        const SizedBox(height: 6),
        TextFormField(
          key: key,
          controller: c,
          keyboardType: numero
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          inputFormatters: numero
              ? [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))]
              : null,
          decoration: InputDecoration(suffixText: sufixo),
          validator: validator,
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              label: 'Vínculo',
              title: widget.existente == null
                  ? 'Novo vínculo'
                  : 'Editar vínculo',
              onBack: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    _campo(
                      'INSTITUIÇÃO',
                      _inst,
                      key: const Key('contrato_instituicao'),
                      validator: (v) => (v == null || v.trim().length < 2)
                          ? 'Informe a instituição.'
                          : null,
                    ),
                    _campo('CARGO / FUNÇÃO', _cargo),
                    Row(
                      children: [
                        Expanded(
                          child: _campo(
                            'CARGA HORÁRIA SEMANAL',
                            _carga,
                            numero: true,
                            sufixo: 'h',
                            validator: _validarHoras,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _campo(
                            'LIMITE SEMANAL',
                            _limite,
                            numero: true,
                            sufixo: 'h',
                            validator: _validarHoras,
                          ),
                        ),
                      ],
                    ),
                    const Text('REMUNERAÇÃO', style: AppText.label),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        for (final t in TipoRemuneracao.values)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: SizedBox(
                                height: 36,
                                child: SelectChip(
                                  label: t.label,
                                  selecionado: t == _tipo,
                                  onTap: () => setState(() => _tipo = t),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _campo(
                      'VALOR (R\$)',
                      _valor,
                      numero: true,
                      validator: (v) =>
                          _num(v ?? '') == null ? 'Número inválido.' : null,
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      key: const Key('salvar_contrato'),
                      onPressed: _salvar,
                      child: const Text('SALVAR VÍNCULO'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
