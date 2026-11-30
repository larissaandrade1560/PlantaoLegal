import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/plantao.dart';
import '../../../domain/services/conflict_detector.dart';
import '../../providers/providers.dart';
import '../../widgets/activity_chips.dart';
import '../../widgets/common.dart';
import '../contratos/contratos_screen.dart';

/// Abre o formulário em modo edição (CRUD: atualizar).
Future<void> abrirEdicaoPlantao(BuildContext context, Plantao p) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => PlantaoFormScreen(existente: p)),
  );
}

/// CRUD: excluir, com confirmação.
Future<void> excluirPlantaoComConfirmacao(
  BuildContext context,
  WidgetRef ref,
  Plantao p,
) async {
  final ok = await confirmar(
    context,
    titulo: 'Excluir plantão?',
    mensagem:
        'O plantão de ${DateFormat('dd/MM HH:mm').format(p.inicioLocal)} '
        'será removido e as horas recalculadas.',
  );
  if (!ok) return;
  await ref.read(jornadaProvider.notifier).excluirPlantao(p.id);
  await ref.read(notificationServiceProvider).cancelarLembreteFim(p.id);
}

/// Tela 2 do protótipo: formulário de plantão (criar/editar).
class PlantaoFormScreen extends ConsumerStatefulWidget {
  const PlantaoFormScreen({super.key, this.existente, this.aoSalvar});

  final Plantao? existente;

  /// Quando usado como aba, volta para o Resumo após salvar.
  final VoidCallback? aoSalvar;

  @override
  ConsumerState<PlantaoFormScreen> createState() => _PlantaoFormScreenState();
}

class _PlantaoFormScreenState extends ConsumerState<PlantaoFormScreen> {
  late DateTime _data;
  late TimeOfDay _inicio;
  late TimeOfDay _fim;
  int _diasExtras = 0;
  TipoAtividade? _tipo;
  String? _contratoId;
  bool _salvando = false;

  bool get _editando => widget.existente != null;

  @override
  void initState() {
    super.initState();
    _preencher();
  }

  /// Valores padrão pensados para registrar em menos de 30 segundos:
  /// hoje, mesmos horários e vínculo do último plantão.
  void _preencher() {
    final e = widget.existente;
    if (e != null) {
      final ini = e.inicioLocal;
      final fim = e.fimLocal;
      _data = inicioDoDia(ini);
      _inicio = TimeOfDay.fromDateTime(ini);
      _fim = TimeOfDay.fromDateTime(fim);
      final fimSemExtras = calcularFim(
        inicioLocal: ini,
        horaFim: fim.hour,
        minutoFim: fim.minute,
      );
      _diasExtras =
          inicioDoDia(fim).difference(inicioDoDia(fimSemExtras)).inHours ~/ 24;
      if (_diasExtras < 0) _diasExtras = 0;
      _tipo = e.tipoAtividade;
      _contratoId = e.contratoId;
      return;
    }
    final agora = ref.read(relogioProvider)();
    _data = inicioDoDia(agora);
    final ultimos = ref.read(jornadaProvider).plantoes;
    if (ultimos.isNotEmpty) {
      final u = ultimos.first; // lista ordenada do mais recente
      _inicio = TimeOfDay.fromDateTime(u.inicioLocal);
      _fim = TimeOfDay.fromDateTime(u.fimLocal);
      _tipo = u.tipoAtividade;
      _contratoId = u.contratoId;
    } else {
      _inicio = const TimeOfDay(hour: 7, minute: 0);
      _fim = const TimeOfDay(hour: 19, minute: 0);
    }
    _tipo ??= ref.read(authStateProvider).value?.profissao;
    _diasExtras = 0;
  }

  DateTime get _inicioLocal => combinar(_data, _inicio.hour, _inicio.minute);
  DateTime get _fimLocal => calcularFim(
    inicioLocal: _inicioLocal,
    horaFim: _fim.hour,
    minutoFim: _fim.minute,
    diasExtras: _diasExtras,
  );

  Plantao _montar(String contratoId) {
    return Plantao(
      id: widget.existente?.id ?? 'p${DateTime.now().microsecondsSinceEpoch}',
      contratoId: contratoId,
      inicio: _inicioLocal,
      fim: _fimLocal,
      tipoAtividade: _tipo ?? TipoAtividade.medico,
      observacao: widget.existente?.observacao ?? '',
      updatedAt: DateTime.now().toUtc(),
    );
  }

  Future<void> _escolherData() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      locale: const Locale('pt', 'BR'),
    );
    if (d != null) setState(() => _data = d);
  }

  Future<void> _escolherHora(bool inicio) async {
    final t = await showTimePicker(
      context: context,
      initialTime: inicio ? _inicio : _fim,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (t == null) return;
    setState(() => inicio ? _inicio = t : _fim = t);
  }

  Future<void> _salvar(List<Alerta> alertas, String? contratoId) async {
    if (contratoId == null) {
      _mensagem('Cadastre um vínculo antes de registrar o plantão.');
      return;
    }
    if (alertas.any((a) => a.bloqueante)) {
      _mensagem('Conflito de escala: ajuste os horários sobrepostos.');
      return;
    }
    final p = _montar(contratoId);
    if (p.horas > 72) {
      _mensagem('Duração acima de 72h: verifique as datas.');
      return;
    }
    setState(() => _salvando = true);
    try {
      await ref.read(jornadaProvider.notifier).salvarPlantao(p);
      final notif = ref.read(notificationServiceProvider);
      if (p.fim.isAfter(DateTime.now().toUtc())) {
        await notif.agendarLembreteFim(p);
      } else {
        await notif.cancelarLembreteFim(p.id);
      }
      if (!mounted) return;
      final avisos = alertas.where((a) => !a.bloqueante).length;
      _mensagem(
        'Plantão salvo · ${formatarHoras(p.horas)}'
        '${avisos > 0 ? ' · $avisos alerta(s)' : ''}',
      );
      if (_editando) {
        Navigator.of(context).pop();
      } else {
        setState(_preencher);
        widget.aoSalvar?.call();
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  void _mensagem(String m) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  @override
  Widget build(BuildContext context) {
    final jornada = ref.watch(jornadaProvider);
    final contratos = jornada.contratos;
    var contratoId = _contratoId;
    if (contratoId == null || jornada.contrato(contratoId) == null) {
      contratoId = contratos.isEmpty ? null : contratos.first.id;
    }
    final previa = _montar(contratoId ?? '_');
    final alertas = ConflictDetector.validarNovo(previa, jornada.plantoes);
    final duracao = _fimLocal.toUtc().difference(_inicioLocal.toUtc());
    final horas = duracao.inMinutes / 60;
    final diasDepois =
        inicioDoDia(_fimLocal).difference(inicioDoDia(_inicioLocal)).inHours ~/
        24;
    final dataFmt = toBeginningOfSentenceCase(
      DateFormat("EEE, dd/MM/yyyy", 'pt_BR').format(_data).replaceAll('.', ''),
    );
    final fimFmt = DateFormat(
      "EEE dd/MM 'às' HH:mm",
      'pt_BR',
    ).format(_fimLocal);

    final conteudo = ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Panel(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('DURAÇÃO CALCULADA', style: AppText.label),
                    const SizedBox(height: 6),
                    Text(
                      formatarHoras(horas),
                      key: const Key('duracao'),
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (diasDepois > 0)
                      Text(
                        'Termina ${fimFmt.replaceAll('.', '')}',
                        style: AppText.small,
                      ),
                  ],
                ),
              ),
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: const Color(0xFF2B1D12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.schedule, color: AppColors.orange),
              ),
            ],
          ),
        ),
        const SectionLabel('Data do plantão'),
        _CampoToque(
          key: const Key('campo_data'),
          texto: dataFmt,
          icone: Icons.calendar_today_outlined,
          onTap: _escolherData,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            const Expanded(child: SectionLabel('Início')),
            const SizedBox(width: 10),
            Expanded(
              child: SectionLabel(
                'Fim',
                trailing: diasDepois > 0
                    ? Text(
                        '+$diasDepois DIA${diasDepois > 1 ? 'S' : ''}',
                        style: AppText.label.copyWith(color: AppColors.orange),
                      )
                    : null,
              ),
            ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _CampoToque(
                key: const Key('campo_inicio'),
                texto: _inicio.format24(),
                onTap: () => _escolherHora(true),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _CampoToque(
                key: const Key('campo_fim'),
                texto: _fim.format24(),
                onTap: () => _escolherHora(false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Plantão de vários dias (dias extras)',
                style: AppText.small,
              ),
            ),
            IconButton(
              tooltip: 'Menos um dia',
              visualDensity: VisualDensity.compact,
              onPressed: _diasExtras == 0
                  ? null
                  : () => setState(() => _diasExtras--),
              icon: const Icon(Icons.remove, size: 16),
            ),
            Text('$_diasExtras', style: const TextStyle(fontSize: 12)),
            IconButton(
              tooltip: 'Mais um dia',
              visualDensity: VisualDensity.compact,
              onPressed: _diasExtras >= 2
                  ? null
                  : () => setState(() => _diasExtras++),
              icon: const Icon(Icons.add, size: 16),
            ),
          ],
        ),
        SectionLabel(
          'Vínculo',
          trailing: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const ContratosScreen()),
            ),
            child: Text(
              contratos.isEmpty ? '+ CADASTRAR' : 'GERENCIAR',
              style: AppText.label.copyWith(color: AppColors.blue),
            ),
          ),
        ),
        if (contratos.isEmpty)
          const Panel(
            child: Text(
              'Nenhum vínculo cadastrado. Todo plantão pertence a um contrato '
              '(hospital, empresa...).',
              style: AppText.small,
            ),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in contratos)
                SizedBox(
                  height: 36,
                  child: SelectChip(
                    label: '  ${c.instituicao}  ',
                    selecionado: c.id == contratoId,
                    onTap: () => setState(() => _contratoId = c.id),
                  ),
                ),
            ],
          ),
        const SectionLabel('Tipo de atividade'),
        ActivityChips(
          selecionado: _tipo ?? TipoAtividade.medico,
          onChanged: (t) => setState(() => _tipo = t),
        ),
        if (alertas.isNotEmpty) ...[
          const SizedBox(height: 14),
          for (final a in alertas) AlertaCard(a),
        ],
        const SizedBox(height: 18),
        FilledButton(
          key: const Key('salvar_plantao'),
          onPressed: _salvando || horas <= 0
              ? null
              : () => _salvar(alertas, contratoId),
          child: Text(_editando ? 'ATUALIZAR PLANTÃO' : 'SALVAR PLANTÃO'),
        ),
        if (_editando) ...[
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: () async {
              await excluirPlantaoComConfirmacao(
                context,
                ref,
                widget.existente!,
              );
              if (context.mounted &&
                  ref
                          .read(jornadaProvider)
                          .plantoes
                          .any((p) => p.id == widget.existente!.id) ==
                      false) {
                Navigator.of(context).pop();
              }
            },
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
            child: const Text('EXCLUIR PLANTÃO'),
          ),
        ],
      ],
    );

    final header = ScreenHeader(
      label: 'Registro',
      title: _editando ? 'Editar Plantão' : 'Novo Plantão',
      onBack: _editando
          ? () => Navigator.of(context).pop()
          : () => ref.read(abaProvider.notifier).ir(0),
    );

    final corpo = Column(
      children: [
        header,
        Expanded(child: conteudo),
      ],
    );
    if (!_editando) return corpo;
    return Scaffold(body: SafeArea(child: corpo));
  }
}

class _CampoToque extends StatelessWidget {
  const _CampoToque({
    super.key,
    required this.texto,
    required this.onTap,
    this.icone,
  });

  final String texto;
  final VoidCallback onTap;
  final IconData? icone;

  @override
  Widget build(BuildContext context) => Panel(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    child: Row(
      children: [
        Expanded(child: Text(texto, style: const TextStyle(fontSize: 14))),
        Icon(icone ?? Icons.access_time, size: 16, color: AppColors.muted),
      ],
    ),
  );
}

extension on TimeOfDay {
  String format24() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
