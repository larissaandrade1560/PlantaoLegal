import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../core/utils/date_utils.dart';
import '../../domain/entities/app_user.dart';
import '../../domain/entities/contrato.dart';
import '../../domain/services/battery_calculator.dart';
import '../../domain/services/conflict_detector.dart';
import '../../domain/services/monthly_stats.dart';
import '../../domain/services/workload_calculator.dart';

/// Geração local de relatórios (PDF completo e CSV para Excel).
/// Nada aqui acessa a rede.
class ReportService {
  const ReportService();

  static final _dia = DateFormat('EEE dd/MM/yyyy', 'pt_BR');
  static final _hora = DateFormat('HH:mm', 'pt_BR');
  static final _mes = DateFormat('MMMM yyyy', 'pt_BR');
  static final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');

  String nomeArquivo(DateTime mes, String extensao) =>
      'plantao-legal-${DateFormat('yyyy-MM').format(mes)}.$extensao';

  String _contrato(Iterable<Contrato> contratos, String id) =>
      contratos.where((c) => c.id == id).firstOrNull?.instituicao ?? '-';

  /// CSV separado por ";" com BOM UTF-8 (abre corretamente no Excel pt-BR).
  String gerarCsv(EstatisticasMensais est, Iterable<Contrato> contratos) {
    final num = NumberFormat('0.00', 'pt_BR');
    final linhas = <String>[
      'Data;Inicio;Fim;Termino;Vinculo;Atividade;Horas;Horas noturnas',
      for (final p in est.plantoes)
        [
          DateFormat('dd/MM/yyyy').format(p.inicioLocal),
          _hora.format(p.inicioLocal),
          _hora.format(p.fimLocal),
          DateFormat('dd/MM/yyyy').format(p.fimLocal),
          _csv(_contrato(contratos, p.contratoId)),
          p.tipoAtividade.label,
          num.format(p.horas),
          num.format(WorkloadCalculator.horasNoturnas(p)),
        ].join(';'),
      '',
      'Resumo;;;;;;;',
      'Horas no mes;${num.format(est.horas)}',
      'Plantoes;${est.plantoes.length}',
      'Media semanal;${num.format(est.mediaSemanal)}',
      'Semanas acima de 60h;${est.semanasAcimaDoLimite}',
      'Bateria media (%);${est.bateriaMedia.round()}',
    ];
    return '﻿${linhas.join('\r\n')}\r\n';
  }

  Uint8List csvBytes(String csv) => Uint8List.fromList(utf8.encode(csv));

  String _csv(String v) =>
      v.contains(';') || v.contains('"') ? '"${v.replaceAll('"', '""')}"' : v;

  /// PDF completo do mês: identificação, estatísticas, bateria, vínculos,
  /// alertas e todos os plantões.
  Future<Uint8List> gerarPdf({
    required EstatisticasMensais est,
    required Iterable<Contrato> contratos,
    required AppUser usuario,
    required Bateria bateriaAtual,
    required List<Alerta> alertas,
  }) async {
    final doc = pw.Document(
      title: 'Plantão Legal - ${_mes.format(est.mes)}',
      author: usuario.nome.isEmpty ? usuario.email : usuario.nome,
    );
    const azul = PdfColor.fromInt(0xFF2F6FD6);
    const cinza = PdfColor.fromInt(0xFF5B6470);
    final status = est.dentroDoLimite
        ? 'Dentro do limite NR-17 (60h semanais)'
        : '${est.semanasAcimaDoLimite} semana(s) acima de 60h - risco de fadiga';

    pw.Widget celula(String titulo, String valor) => pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: PdfColors.grey400),
        borderRadius: pw.BorderRadius.circular(4),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            titulo.toUpperCase(),
            style: const pw.TextStyle(fontSize: 7, color: cinza),
          ),
          pw.SizedBox(height: 3),
          pw.Text(
            valor,
            style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
          ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        header: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'PLANTÃO LEGAL',
              style: pw.TextStyle(
                color: azul,
                fontWeight: pw.FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            pw.Text(
              'Relatório mensal - ${_mes.format(est.mes)}',
              style: const pw.TextStyle(fontSize: 9, color: cinza),
            ),
          ],
        ),
        footer: (ctx) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Gerado localmente em '
              '${DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now())}. '
              'Documento confidencial.',
              style: const pw.TextStyle(fontSize: 7, color: cinza),
            ),
            pw.Text(
              'Página ${ctx.pageNumber}/${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 7, color: cinza),
            ),
          ],
        ),
        build: (ctx) => [
          pw.SizedBox(height: 12),
          pw.Text(
            usuario.nome.isEmpty ? usuario.email : usuario.nome,
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text(
            '${usuario.profissao.label} - ${usuario.email}',
            style: const pw.TextStyle(fontSize: 9, color: cinza),
          ),
          pw.SizedBox(height: 14),
          pw.GridView(
            crossAxisCount: 4,
            childAspectRatio: 0.45,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            children: [
              celula('Horas no mês', formatarHoras(est.horas)),
              celula('Plantões', '${est.plantoes.length}'),
              celula('Média semanal', formatarHoras(est.mediaSemanal)),
              celula('Semanas > 60h', '${est.semanasAcimaDoLimite}'),
              celula('Horas noturnas', formatarHoras(est.horasNoturnas)),
              celula('Maior plantão', formatarHoras(est.maiorPlantao)),
              celula('Bateria média', '${est.bateriaMedia.round()}%'),
              celula(
                'Bateria atual',
                '${bateriaAtual.percentual}% ${bateriaAtual.status.label}',
              ),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            color: est.dentroDoLimite
                ? const PdfColor.fromInt(0xFFE3F5EA)
                : const PdfColor.fromInt(0xFFFBE4E6),
            child: pw.Text(status, style: const pw.TextStyle(fontSize: 10)),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'VÍNCULOS',
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(
              fontSize: 8,
              fontWeight: pw.FontWeight.bold,
            ),
            cellStyle: const pw.TextStyle(fontSize: 8),
            headers: [
              'Instituição',
              'Plantões',
              'Horas',
              'Limite semanal',
              'Remuneração estimada',
            ],
            data: [
              for (final c in est.porContrato)
                [
                  c.contrato.instituicao,
                  '${c.plantoes}',
                  formatarHoras(c.horas),
                  formatarHorasCurto(c.contrato.limiteSemanal),
                  _moeda.format(c.remuneracaoEstimada),
                ],
              [
                'TOTAL',
                '${est.plantoes.length}',
                formatarHoras(est.horas),
                '',
                _moeda.format(est.remuneracaoTotal),
              ],
            ],
          ),
          if (alertas.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            pw.Text(
              'ALERTAS DA SEMANA ATUAL',
              style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
            ),
            for (final a in alertas)
              pw.Bullet(
                text: '${a.titulo}: ${a.mensagem}',
                style: const pw.TextStyle(fontSize: 8),
              ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'REGISTROS DO MÊS',
            style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          if (est.plantoes.isEmpty)
            pw.Text(
              'Nenhum plantão registrado.',
              style: const pw.TextStyle(fontSize: 9),
            )
          else
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
              ),
              cellStyle: const pw.TextStyle(fontSize: 8),
              headers: [
                'Data',
                'Início',
                'Fim',
                'Vínculo',
                'Atividade',
                'Horas',
                'Noturnas',
              ],
              data: [
                for (final p in est.plantoes)
                  [
                    _dia.format(p.inicioLocal),
                    _hora.format(p.inicioLocal),
                    mesmoDia(p.inicioLocal, p.fimLocal)
                        ? _hora.format(p.fimLocal)
                        : '${_hora.format(p.fimLocal)} '
                              '(${DateFormat('dd/MM').format(p.fimLocal)})',
                    _contrato(contratos, p.contratoId),
                    p.tipoAtividade.label,
                    formatarHoras(p.horas),
                    formatarHoras(WorkloadCalculator.horasNoturnas(p)),
                  ],
              ],
            ),
          pw.SizedBox(height: 16),
          pw.Text(
            'A "Bateria Humana" considera horas trabalhadas, plantões '
            'noturnos, dias consecutivos, descanso entre jornadas (mínimo '
            '11h) e jornadas acima de 12h. Indicador informativo, não '
            'substitui avaliação médica.',
            style: const pw.TextStyle(fontSize: 7, color: cinza),
          ),
        ],
      ),
    );
    return doc.save();
  }
}
