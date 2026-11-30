import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../data/sync/sync_service.dart';
import '../../../domain/services/battery_calculator.dart';
import '../../../domain/services/workload_calculator.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';
import '../contratos/contratos_screen.dart';
import '../plantao/plantao_form_screen.dart';
import 'profile_sheet.dart';

/// Tela 1 do protótipo: resumo da semana e "Bateria Humana" consolidada.
class SummaryScreen extends ConsumerWidget {
  const SummaryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agora = ref.watch(relogioProvider)();
    final jornada = ref.watch(jornadaProvider);
    final bateria = ref.watch(bateriaSemanaProvider);
    final alertas = ref.watch(alertasSemanaProvider);
    final previsao = ref.watch(previsaoProvider);
    final horasMes = WorkloadCalculator.horasNoMes(jornada.plantoes, agora);
    final daSemana = WorkloadCalculator.doIntervalo(
      jornada.plantoes,
      inicioDaSemana(agora),
      fimDaSemana(agora),
    ).reversed.toList();
    final conflitantes = {
      for (final a in alertas)
        if (a.bloqueante) ...a.plantaoIds,
    };
    final hoje = diaCurto(agora);
    final cor = corDaBateria(bateria);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('PLANTÃO LEGAL', style: AppText.label),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(fontSize: 12),
                        children: [
                          TextSpan(text: '$hoje  '),
                          TextSpan(
                            text: '● ',
                            style: TextStyle(color: cor, fontSize: 10),
                          ),
                          TextSpan(
                            text:
                                '${formatarHorasCurto(bateria.horasSemana)} / 60h',
                            style: TextStyle(color: cor, fontSize: 10),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const _SyncIndicator(),
              IconButton(
                tooltip: 'Vínculos',
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const ContratosScreen(),
                  ),
                ),
                icon: const Icon(
                  Icons.work_outline,
                  size: 20,
                  color: AppColors.muted,
                ),
              ),
              IconButton(
                key: const Key('perfil'),
                tooltip: 'Perfil',
                onPressed: () => mostrarPerfil(context),
                icon: const Icon(
                  Icons.account_circle_outlined,
                  size: 22,
                  color: AppColors.muted,
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: StatCard(
                label: 'Semana',
                value: formatarHorasCurto(bateria.horasSemana),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(
                label: 'Mês',
                value: formatarHorasCurto(horasMes),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: StatCard(label: 'Plantões', value: '${daSemana.length}'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _BatteryPanel(bateria: bateria),
        if (alertas.isNotEmpty) ...[
          const SectionLabel('Alertas'),
          for (final a in alertas) AlertaCard(a),
        ],
        ...[const SectionLabel('Por vínculo'), _PorVinculo(agora: agora)],
        SectionLabel(
          'Plantões desta semana',
          trailing: Text(
            '${DateFormat('dd MMM', 'pt_BR').format(inicioDaSemana(agora)).toUpperCase()}'
            ' - '
            '${DateFormat('dd MMM', 'pt_BR').format(fimDaSemana(agora).subtract(const Duration(hours: 1))).toUpperCase()}',
            style: AppText.label,
          ),
        ),
        if (daSemana.isEmpty)
          const Panel(
            child: Text(
              'Nenhum plantão registrado nesta semana.',
              style: AppText.small,
            ),
          ),
        for (final p in daSemana)
          PlantaoTile(
            plantao: p,
            instituicao: jornada.contratos.length > 1
                ? jornada.contrato(p.contratoId)?.instituicao
                : null,
            conflito: conflitantes.contains(p.id),
            onTap: () => abrirEdicaoPlantao(context, p),
            onDelete: () => excluirPlantaoComConfirmacao(context, ref, p),
          ),
        const SizedBox(height: 8),
        FilledButton(
          key: const Key('novo_plantao'),
          onPressed: () => ref.read(abaProvider.notifier).ir(1),
          child: const Text('+  NOVO PLANTÃO'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => ref.read(abaProvider.notifier).ir(2),
                child: const Text('VER MÊS'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => ref.read(abaProvider.notifier).ir(3),
                child: const Text('RELATÓRIO PDF'),
              ),
            ),
          ],
        ),
        const SectionLabel('Previsão de exaustão · próximas 2 semanas'),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final s in previsao.semanas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _LinhaPrevisao(
                    titulo: s.inicio == inicioDaSemana(agora)
                        ? 'Esta semana'
                        : 'Próxima semana',
                    horas: s.horasProjetadas,
                    agendadas: s.horasAgendadas,
                    probabilidade: s.probabilidade,
                  ),
                ),
              Text(
                'Projeção = escala cadastrada + média das últimas 4 semanas '
                '(${formatarHorasCurto(previsao.mediaHistorica)}/semana) '
                'para os dias sem plantão.',
                style: AppText.small.copyWith(fontSize: 9),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BatteryPanel extends StatelessWidget {
  const _BatteryPanel({required this.bateria});
  final Bateria bateria;

  @override
  Widget build(BuildContext context) {
    final cor = corDaBateria(bateria);
    final restante = (kLimiteSemanalHoras - bateria.horasSemana);
    final progresso = (bateria.horasSemana / kLimiteSemanalHoras).clamp(
      0.0,
      1.0,
    );
    return Panel(
      padding: const EdgeInsets.all(16),
      borderColor: bateria.acimaDoLimite
          ? AppColors.red.withValues(alpha: 0.6)
          : AppColors.border,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Column(
            children: [
              BatteryIcon(
                key: const Key('bateria'),
                carga: bateria.carga,
                cor: cor,
                width: 52,
                height: 96,
              ),
              const SizedBox(height: 8),
              Text(
                bateria.status.label,
                style: TextStyle(
                  color: cor,
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                ),
              ),
            ],
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('ESTA SEMANA', style: AppText.label),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: formatarHorasCurto(bateria.horasSemana)
                            .replaceAll('h', ''),
                        style: const TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const TextSpan(
                        text: 'h',
                        style: TextStyle(fontSize: 14, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                const Text('de 60h (limite NR-17 / OMS)', style: AppText.small),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progresso,
                    minHeight: 5,
                    color: cor,
                    backgroundColor: AppColors.border,
                  ),
                ),
                const SizedBox(height: 4),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '0h',
                      style: TextStyle(fontSize: 8, color: AppColors.muted),
                    ),
                    Text(
                      '60h',
                      style: TextStyle(fontSize: 8, color: AppColors.muted),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  restante >= 0
                      ? 'Restam ${formatarHoras(restante)} esta semana'
                      : 'Excedeu ${formatarHoras(-restante)} · risco de fadiga',
                  style: TextStyle(
                    fontSize: 10,
                    color: restante >= 0 ? AppColors.muted : AppColors.red,
                  ),
                ),
                if (bateria.horasNoturnas > 0 || bateria.descansosCurtos > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      [
                        if (bateria.horasNoturnas > 0)
                          '${formatarHorasCurto(bateria.horasNoturnas)} noturnas',
                        if (bateria.descansosCurtos > 0)
                          '${bateria.descansosCurtos} descanso(s) < 11h',
                        if (bateria.maiorSequencia > 2)
                          '${bateria.maiorSequencia} dias seguidos',
                      ].join(' · '),
                      style: AppText.small.copyWith(fontSize: 9),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PorVinculo extends ConsumerWidget {
  const _PorVinculo({required this.agora});
  final DateTime agora;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final j = ref.watch(jornadaProvider);
    if (j.contratos.isEmpty) {
      return Panel(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => const ContratosScreen()),
        ),
        child: const Row(
          children: [
            Icon(Icons.add_business_outlined, color: AppColors.blue, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Cadastre seu primeiro vínculo (hospital, empresa...) para '
                'registrar plantões.',
                style: AppText.small,
              ),
            ),
          ],
        ),
      );
    }
    final ini = inicioDaSemana(agora);
    final fim = fimDaSemana(agora);
    return Panel(
      child: Column(
        children: [
          for (final c in j.contratos)
            Builder(
              builder: (context) {
                final h = WorkloadCalculator.horasNoIntervalo(
                  j.plantoes.where((p) => p.contratoId == c.id),
                  ini,
                  fim,
                );
                final excedeu = h > c.limiteSemanal;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.instituicao,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                          Text(
                            '${formatarHorasCurto(h)} / ${formatarHorasCurto(c.limiteSemanal)}',
                            style: TextStyle(
                              fontSize: 11,
                              color: excedeu ? AppColors.red : AppColors.orange,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: c.limiteSemanal <= 0
                              ? 0
                              : (h / c.limiteSemanal).clamp(0.0, 1.0),
                          minHeight: 3,
                          color: excedeu ? AppColors.red : AppColors.blue,
                          backgroundColor: AppColors.border,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _LinhaPrevisao extends StatelessWidget {
  const _LinhaPrevisao({
    required this.titulo,
    required this.horas,
    required this.agendadas,
    required this.probabilidade,
  });

  final String titulo;
  final double horas;
  final double agendadas;
  final double probabilidade;

  @override
  Widget build(BuildContext context) {
    final pct = (probabilidade * 100).round();
    final cor = pct >= 50
        ? AppColors.red
        : pct >= 20
        ? AppColors.orange
        : AppColors.blue;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(titulo, style: const TextStyle(fontSize: 12))),
            Text(
              '$pct% de risco',
              style: TextStyle(
                fontSize: 11,
                color: cor,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: probabilidade,
            minHeight: 3,
            color: cor,
            backgroundColor: AppColors.border,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          '${formatarHorasCurto(agendadas)} na escala · '
          '${formatarHorasCurto(horas)} projetadas',
          style: AppText.small.copyWith(fontSize: 9),
        ),
      ],
    );
  }
}

class _SyncIndicator extends ConsumerWidget {
  const _SyncIndicator();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(syncStatusProvider);
    if (status == null) return const SizedBox.shrink();
    return ValueListenableBuilder<SyncStatus>(
      valueListenable: status,
      builder: (context, s, _) {
        final IconData icone;
        final Color cor;
        final String dica;
        if (s.sincronizando) {
          icone = Icons.sync;
          cor = AppColors.blue;
          dica = 'Sincronizando...';
        } else if (!s.wifi) {
          icone = Icons.wifi_off;
          cor = AppColors.muted;
          dica = s.pendentes > 0
              ? 'Offline · ${s.pendentes} alteração(ões) aguardando Wi-Fi'
              : 'Offline · dados salvos no aparelho';
        } else if (s.pendentes > 0 || s.ultimoErro != null) {
          icone = Icons.cloud_upload_outlined;
          cor = AppColors.orange;
          dica = s.ultimoErro ?? '${s.pendentes} pendente(s)';
        } else {
          icone = Icons.cloud_done_outlined;
          cor = AppColors.green;
          dica = 'Sincronizado via Wi-Fi';
        }
        return IconButton(
          tooltip: dica,
          onPressed: () {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(dica)));
            ref.read(sessaoProvider)?.sync.sincronizar();
          },
          icon: Icon(icone, size: 18, color: cor),
        );
      },
    );
  }
}
