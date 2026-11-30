import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../providers/providers.dart';
import '../../widgets/common.dart';

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: r'R$');

/// Tela 4 do protótipo: relatório mensal e exportação (PDF e CSV).
///
/// Todo o processamento é local. O arquivo gerado é guardado no aparelho
/// apenas cifrado (AES-256-GCM); a versão legível só existe no momento do
/// compartilhamento (WhatsApp, e-mail...) escolhido pelo usuário.
class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});

  @override
  ConsumerState<ExportScreen> createState() => _ExportScreenState();
}

enum _Etapa { inicial, gerando, pronto, exportado }

class _ExportScreenState extends ConsumerState<ExportScreen> {
  _Etapa _etapa = _Etapa.inicial;
  Uint8List? _pdf;
  DateTime? _mesGerado;

  Future<void> _gerar() async {
    final mes = ref.read(mesSelecionadoProvider);
    final usuario = ref.read(authStateProvider).value;
    if (usuario == null) return;
    setState(() => _etapa = _Etapa.gerando);
    try {
      final est = ref.read(estatisticasMesProvider(mes));
      final pdf = await ref
          .read(reportServiceProvider)
          .gerarPdf(
            est: est,
            contratos: ref.read(jornadaProvider).contratos,
            usuario: usuario,
            bateriaAtual: ref.read(bateriaSemanaProvider),
            alertas: ref.read(alertasSemanaProvider),
          );
      // Cópia local somente criptografada.
      final cifrado = await ref.read(reportCipherProvider).cifrar(pdf);
      await ref
          .read(localStoreProvider)
          .gravarTexto(
            'u_${usuario.uid}_relatorio_${DateFormat('yyyy-MM').format(mes)}',
            cifrado,
          );
      if (!mounted) return;
      setState(() {
        _pdf = pdf;
        _mesGerado = mes;
        _etapa = _Etapa.pronto;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _etapa = _Etapa.inicial);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Falha ao gerar o relatório: $e')));
    }
  }

  Future<void> _compartilhar(
    Uint8List bytes,
    String nome,
    String mime,
    String texto,
  ) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: mime, name: nome)],
          fileNameOverrides: [nome],
          subject: nome,
          text: texto,
        ),
      );
      return;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Não foi possível compartilhar: $e')),
      );
      rethrow;
    }
  }

  Future<void> _exportarPdf() async {
    final pdf = _pdf;
    final mes = _mesGerado;
    if (pdf == null || mes == null) return;
    final nome = ref.read(reportServiceProvider).nomeArquivo(mes, 'pdf');
    try {
      await _compartilhar(
        pdf,
        nome,
        'application/pdf',
        'Relatório de plantões - Plantão Legal',
      );
      if (mounted) setState(() => _etapa = _Etapa.exportado);
    } catch (_) {}
  }

  Future<void> _exportarCsv() async {
    final mes = ref.read(mesSelecionadoProvider);
    final service = ref.read(reportServiceProvider);
    final csv = service.gerarCsv(
      ref.read(estatisticasMesProvider(mes)),
      ref.read(jornadaProvider).contratos,
    );
    try {
      await _compartilhar(
        service.csvBytes(csv),
        service.nomeArquivo(mes, 'csv'),
        'text/csv',
        'Plantões em CSV (Excel) - Plantão Legal',
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final mes = ref.watch(mesSelecionadoProvider);
    final est = ref.watch(estatisticasMesProvider(mes));
    final jornada = ref.watch(jornadaProvider);
    if (_mesGerado != null && _mesGerado != mes && _etapa != _Etapa.gerando) {
      // Mudou o mês: o relatório anterior não vale para este.
      _etapa = _Etapa.inicial;
      _pdf = null;
      _mesGerado = null;
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        MonthSelector(
          label: 'Relatório',
          mes: mes,
          onChanged: (m) =>
              ref.read(mesSelecionadoProvider.notifier).definir(m),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 2.1,
                children: [
                  StatCard(
                    label: 'Horas no mês',
                    value: formatarHorasCurto(est.horas),
                    big: true,
                  ),
                  StatCard(
                    label: 'Plantões',
                    value: '${est.plantoes.length}',
                    big: true,
                  ),
                  StatCard(
                    label: 'Média semanal',
                    value: formatarHoras(est.mediaSemanal),
                    big: true,
                  ),
                  StatCard(
                    label: 'Semanas > 60h',
                    value: '${est.semanasAcimaDoLimite}',
                    big: true,
                    valueColor: est.dentroDoLimite
                        ? AppColors.text
                        : AppColors.red,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (est.dentroDoLimite)
                const InfoBanner(
                  icon: Icons.check_circle_outline,
                  title: 'Dentro do limite NR-17',
                  text: 'Limite: 60h semanais (NR-17 / OMS)',
                  color: AppColors.green,
                  background: AppColors.greenBg,
                  border: AppColors.greenBorder,
                )
              else
                InfoBanner(
                  icon: Icons.error_outline,
                  title: 'Acima do limite NR-17',
                  text:
                      '${est.semanasAcimaDoLimite} semana(s) acima de 60h. '
                      'Risco de fadiga.',
                  color: AppColors.red,
                  background: AppColors.redBg,
                  border: AppColors.red.withValues(alpha: 0.5),
                ),
              const SizedBox(height: 8),
              const InfoBanner(
                icon: Icons.lock_outline,
                title: 'Processamento 100% local',
                text:
                    'Seus horários não são enviados ou armazenados em '
                    'servidores externos. A cópia do relatório no aparelho '
                    'é criptografada (AES-256).',
              ),
              if (est.porContrato.isNotEmpty) ...[
                const SectionLabel('Estatísticas por vínculo'),
                Panel(
                  child: Column(
                    children: [
                      for (final c in est.porContrato)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.contrato.instituicao,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                              Text(
                                '${formatarHorasCurto(c.horas)} · ${c.plantoes}x · '
                                '${_moeda.format(c.remuneracaoEstimada)}',
                                style: AppText.small,
                              ),
                            ],
                          ),
                        ),
                      const Divider(height: 16),
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Horas noturnas', style: AppText.small),
                          ),
                          Text(
                            formatarHoras(est.horasNoturnas),
                            style: AppText.small,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Remuneração estimada',
                              style: AppText.small,
                            ),
                          ),
                          Text(
                            _moeda.format(est.remuneracaoTotal),
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.green,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SectionLabel('Registros do mês'),
              if (est.plantoes.isEmpty)
                const Panel(
                  child: Text(
                    'Nenhum plantão neste mês.',
                    style: AppText.small,
                  ),
                ),
              for (final p in est.plantoes.reversed)
                PlantaoTile(
                  plantao: p,
                  instituicao: jornada.contratos.length > 1
                      ? jornada.contrato(p.contratoId)?.instituicao
                      : null,
                ),
              const SizedBox(height: 10),
              if (_etapa == _Etapa.inicial || _etapa == _Etapa.gerando)
                FilledButton.icon(
                  key: const Key('gerar_pdf'),
                  onPressed: _etapa == _Etapa.gerando ? null : _gerar,
                  icon: _etapa == _Etapa.gerando
                      ? const SizedBox.square(
                          dimension: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download, size: 16),
                  label: const Text('GERAR RELATÓRIO PDF'),
                )
              else
                FilledButton.icon(
                  onPressed: _gerar,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.green,
                    foregroundColor: const Color(0xFF04140A),
                  ),
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('RELATÓRIO PRONTO'),
                ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('exportar_pdf'),
                onPressed: _pdf == null ? null : _exportarPdf,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                  foregroundColor: AppColors.blue,
                  backgroundColor: _etapa == _Etapa.exportado
                      ? const Color(0xFF0B1A2C)
                      : AppColors.panel,
                  side: BorderSide(
                    color: _pdf == null
                        ? AppColors.border
                        : AppColors.blue.withValues(alpha: 0.6),
                  ),
                ),
                icon: const Icon(Icons.download, size: 16),
                label: Text(
                  _etapa == _Etapa.exportado
                      ? 'PDF EXPORTADO'
                      : 'EXPORTAR PDF (WHATSAPP...)',
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('exportar_csv'),
                onPressed: est.plantoes.isEmpty ? null : _exportarCsv,
                icon: const Icon(Icons.table_chart_outlined, size: 16),
                label: const Text('EXPORTAR CSV (EXCEL)'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
