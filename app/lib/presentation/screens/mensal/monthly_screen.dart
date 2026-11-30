import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../domain/entities/plantao.dart';
import '../../../domain/services/workload_calculator.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import '../plantao/plantao_form_screen.dart';

/// Tela 3 do protótipo: visualização mensal (histórico em calendário).
class MonthlyScreen extends ConsumerStatefulWidget {
  const MonthlyScreen({super.key});

  @override
  ConsumerState<MonthlyScreen> createState() => _MonthlyScreenState();
}

class _MonthlyScreenState extends ConsumerState<MonthlyScreen> {
  DateTime? _diaSelecionado;

  @override
  Widget build(BuildContext context) {
    final mes = ref.watch(mesSelecionadoProvider);
    final est = ref.watch(estatisticasMesProvider(mes));
    final jornada = ref.watch(jornadaProvider);
    final agora = ref.watch(relogioProvider)();
    final status = statusDaCarga(est.bateriaMedia);
    final cor = corDoStatus(status);

    // Agrupa por semana (segunda a domingo).
    final semanas = <DateTime, List<Plantao>>{};
    for (final p in est.plantoes.reversed) {
      if (_diaSelecionado != null &&
          !mesmoDia(p.inicioLocal, _diaSelecionado!)) {
        continue;
      }
      semanas.putIfAbsent(inicioDaSemana(p.inicioLocal), () => []).add(p);
    }
    final fmtSemana = DateFormat('dd MMM', 'pt_BR');

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        MonthSelector(
          label: 'Histórico',
          mes: mes,
          onChanged: (m) {
            setState(() => _diaSelecionado = null);
            ref.read(mesSelecionadoProvider.notifier).definir(m);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'BATERIA HUMANA',
                                style: AppText.label,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${est.bateriaMedia.round()}%',
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Text(
                                'média estimada do mês',
                                style: AppText.small,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          status.label,
                          style: TextStyle(
                            color: cor,
                            fontSize: 9,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(width: 10),
                        BatteryIcon(
                          carga: est.bateriaMedia,
                          cor: cor,
                          width: 22,
                          height: 40,
                          showText: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _Calendario(
                      mes: mes,
                      plantoes: jornada.plantoes,
                      hoje: agora,
                      selecionado: _diaSelecionado,
                      onSelecionar: (d) => setState(
                        () => _diaSelecionado =
                            _diaSelecionado != null &&
                                mesmoDia(d, _diaSelecionado!)
                            ? null
                            : d,
                      ),
                    ),
                    const Divider(height: 22),
                    const Row(
                      children: [
                        _Legenda(cor: AppColors.blue, texto: 'Plantão'),
                        SizedBox(width: 14),
                        _Legenda(cor: AppColors.orange, texto: '12h ou mais'),
                        SizedBox(width: 14),
                        _Legenda(cor: AppColors.red, texto: 'Semana > 60h'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'Horas no mês',
                      value: formatarHorasCurto(est.horas),
                      big: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                      label: 'Plantões',
                      value: '${est.plantoes.length}',
                      big: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: StatCard(
                      label: 'Noturnas',
                      value: formatarHorasCurto(est.horasNoturnas),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                      label: 'Maior plantão',
                      value: formatarHorasCurto(est.maiorPlantao),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: StatCard(
                      label: 'Semanas > 60h',
                      value: '${est.semanasAcimaDoLimite}',
                      valueColor: est.semanasAcimaDoLimite > 0
                          ? AppColors.red
                          : AppColors.text,
                    ),
                  ),
                ],
              ),
              if (_diaSelecionado != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Filtrando: ${DateFormat('dd/MM').format(_diaSelecionado!)} '
                    '(toque no dia novamente para limpar)',
                    style: AppText.small,
                  ),
                ),
              if (semanas.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 18),
                  child: Panel(
                    child: Text(
                      'Nenhum plantão neste período.',
                      style: AppText.small,
                    ),
                  ),
                ),
              for (final e in semanas.entries) ...[
                SectionLabel(
                  '${fmtSemana.format(e.key)} - '
                  '${fmtSemana.format(DateTime(e.key.year, e.key.month, e.key.day + 6))}',
                  trailing: Text(
                    formatarHorasCurto(
                      WorkloadCalculator.horasNaSemana(jornada.plantoes, e.key),
                    ),
                    style: AppText.label.copyWith(color: AppColors.blue),
                  ),
                ),
                for (final p in e.value)
                  PlantaoTile(
                    plantao: p,
                    instituicao: jornada.contratos.length > 1
                        ? jornada.contrato(p.contratoId)?.instituicao
                        : null,
                    onTap: () => abrirEdicaoPlantao(context, p),
                    onDelete: () =>
                        excluirPlantaoComConfirmacao(context, ref, p),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Legenda extends StatelessWidget {
  const _Legenda({required this.cor, required this.texto});
  final Color cor;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(color: cor, shape: BoxShape.circle),
      ),
      const SizedBox(width: 5),
      Text(texto, style: AppText.small.copyWith(fontSize: 8)),
    ],
  );
}

class _Calendario extends StatelessWidget {
  const _Calendario({
    required this.mes,
    required this.plantoes,
    required this.hoje,
    required this.onSelecionar,
    this.selecionado,
  });

  final DateTime mes;
  final List<Plantao> plantoes;
  final DateTime hoje;
  final DateTime? selecionado;
  final ValueChanged<DateTime> onSelecionar;

  @override
  Widget build(BuildContext context) {
    const dias = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];
    final primeiro = DateTime(mes.year, mes.month);
    final vazios = primeiro.weekday - 1;
    final total = diasNoMes(mes);

    return Column(
      children: [
        Row(
          children: [
            for (final d in dias)
              Expanded(
                child: Center(
                  child: Text(d, style: AppText.label.copyWith(fontSize: 8)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: vazios + total,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
          ),
          itemBuilder: (context, i) {
            if (i < vazios) return const SizedBox.shrink();
            final dia = DateTime(mes.year, mes.month, i - vazios + 1);
            final fimDia = DateTime(dia.year, dia.month, dia.day + 1);
            final horasDia = WorkloadCalculator.horasNoIntervalo(
              plantoes,
              dia,
              fimDia,
            );
            final doDia = plantoes.where((p) => mesmoDia(p.inicioLocal, dia));
            final temPlantao = horasDia > 0;
            final longo = doDia.any((p) => p.horas >= 12);
            final semanaExcedida =
                temPlantao &&
                WorkloadCalculator.horasNaSemana(plantoes, dia) >
                    kLimiteSemanalHoras;
            final ehHoje = mesmoDia(dia, hoje);
            final sel = selecionado != null && mesmoDia(dia, selecionado!);
            final corBorda = semanaExcedida
                ? AppColors.red
                : temPlantao
                ? AppColors.blue
                : (ehHoje ? AppColors.muted : Colors.transparent);
            return InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => onSelecionar(dia),
              child: Container(
                decoration: BoxDecoration(
                  color: sel
                      ? AppColors.blue.withValues(alpha: 0.25)
                      : temPlantao
                      ? AppColors.blueDark
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: corBorda),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '${dia.day}',
                      style: TextStyle(
                        fontSize: 10,
                        color: temPlantao ? AppColors.blue : AppColors.text,
                        fontWeight: temPlantao
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    if (temPlantao)
                      Container(
                        margin: const EdgeInsets.only(top: 2),
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: longo ? AppColors.orange : AppColors.blue,
                          shape: BoxShape.circle,
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
