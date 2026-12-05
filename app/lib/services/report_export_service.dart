import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/employee.dart';
import '../models/plantao.dart';
import '../models/work_contract.dart';
import 'battery_service.dart';
import 'schedule_validation_service.dart';
import 'workload_calculator.dart';

const _pdfDarkHeader = PdfColor.fromInt(0xFF0F172A);
const _pdfNavyTable = PdfColor.fromInt(0xFF1E293B);
const _pdfBlue = PdfColor.fromInt(0xFF2563EB);
const _pdfAmber = PdfColor.fromInt(0xFFB45309);
const _pdfRed = PdfColor.fromInt(0xFFDC2626);
const _pdfGreen = PdfColor.fromInt(0xFF15803D);
const _pdfMuted = PdfColor.fromInt(0xFF64748B);
const _pdfBorder = PdfColor.fromInt(0xFFCBD5E1);
const _pdfRowAlt = PdfColor.fromInt(0xFFF8FAFC);
const _pdfSoftBlue = PdfColor.fromInt(0xFFEFF6FF);
const _pdfSoftGreen = PdfColor.fromInt(0xFFF0FDF4);
const _pdfSoftRed = PdfColor.fromInt(0xFFFEF2F2);
const _pdfSoftAmber = PdfColor.fromInt(0xFFFFFBEB);

String _capitalizeLabel(String text) =>
    text.isEmpty ? text : '${text[0].toUpperCase()}${text.substring(1)}';

String _formatHoursMinutes(double hours) {
  final totalMinutes = (hours * 60).round();
  final h = totalMinutes ~/ 60;
  final m = totalMinutes % 60;
  return '$h:${m.toString().padLeft(2, '0')}';
}

/// Remove símbolos Unicode fora de Latin-1 que aparecem como caixa "X" na fonte
/// padrão Helvetica do PDF (como bullet "•", traços longos "–"/"—" e setas "→").
String _pdfSafe(String text) => text
    .replaceAll('\u2022', '|')
    .replaceAll('\u2014', '-')
    .replaceAll('\u2013', '-')
    .replaceAll('\u2192', 'a')
    .replaceAll('\u2265', '>=')
    .replaceAll('\u2264', '<=');

int _daysInMonth(int year, int month) => DateTime(year, month + 1, 0).day;

int _weeksOverLimit(List<Plantao> monthItems) {
  final hoursByWeek = <DateTime, double>{};
  for (final item in monthItems) {
    final week = weekStartForDate(item.date);
    hoursByWeek[week] = (hoursByWeek[week] ?? 0) + item.effectiveHours;
  }
  return hoursByWeek.values
      .where((hours) => hours > weeklySafeLimitHours)
      .length;
}

/// Gera o relatório mensal em PDF com layout corporativo limpo, sem caracteres
/// quebrados e com larguras de coluna calibradas.
Future<Uint8List> buildMonthlyReportPdf({
  required DateTime month,
  required List<Plantao> allRecords,
  required List<Employee> employees,
  required List<WorkContract> contracts,
  required bool isRh,
}) async {
  final items =
      allRecords
          .where(
            (item) =>
                item.deletedAt == null &&
                item.date.year == month.year &&
                item.date.month == month.month,
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  final totalHours = items.fold(0.0, (sum, item) => sum + item.effectiveHours);
  final days = _daysInMonth(month.year, month.month);
  final avgWeekly = totalHours / (days / 7);
  final reportEmployees = items.map((item) => item.employeeId).toSet();
  final battery = calculateHumanBatterySnapshot(
    avgWeekly,
    fatigue: reportEmployees.length <= 1
        ? calculateMonthlyAverageWeeklyFatigue(
            records: allRecords,
            month: month,
            employeeId: reportEmployees.isEmpty ? null : reportEmployees.first,
          )
        : FatigueBreakdown.empty,
  );
  final weeksOver = _weeksOverLimit(items);

  final activeContracts = contracts.where((c) => c.active).toList();
  final contractSummary = !isRh && activeContracts.isNotEmpty
      ? activeContracts.map((contract) {
          final contractItems = items
              .where((item) => item.contractId == contract.id)
              .toList();
          final contractHours = contractItems.fold(
            0.0,
            (sum, item) => sum + item.effectiveHours,
          );
          return (
            contract: contract,
            hours: contractHours,
            count: contractItems.length,
          );
        }).toList()
      : const <({WorkContract contract, double hours, int count})>[];

  final workloads = isRh
      ? employees
            .map(
              (employee) => (
                employee: employee,
                workload: calculateEmployeeMonthlyWorkload(
                  employee: employee,
                  records: allRecords,
                  month: month,
                ),
              ),
            )
            .toList()
      : const <({Employee employee, EmployeeMonthlyWorkload workload})>[];

  final employeeIdForAlerts = !isRh
      ? (activeContracts.isNotEmpty
            ? activeContracts.first.employeeId
            : (items.isNotEmpty ? items.first.employeeId : null))
      : null;
  final monthRiskAlerts = employeeIdForAlerts == null
      ? const <ScheduleRiskAlert>[]
      : evaluateScheduleRisks(
          employeeId: employeeIdForAlerts,
          records: allRecords,
          contracts: contracts,
          referenceDate: DateTime(month.year, month.month, 15),
        );

  final monthTitle = _capitalizeLabel(
    DateFormat('MMMM yyyy', 'pt_BR').format(month),
  );
  final generatedAt = DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now());
  final batteryPdfColor = battery.isOverloaded
      ? _pdfRed
      : (battery.label == 'MODERADO' ? _pdfAmber : _pdfBlue);
  final batterySoftBg = battery.isOverloaded
      ? _pdfSoftRed
      : (battery.label == 'MODERADO' ? _pdfSoftAmber : _pdfSoftBlue);

  final pdf = pw.Document(
    title: 'Plantão Legal - Relatório Mensal ($monthTitle)',
    author: 'Plantão Legal',
  );

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 32),
      footer: (context) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _pdfBorder, width: 0.6)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Plantão Legal - Relatório gerado localmente (uso informativo)',
              style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
            ),
            pw.Text(
              'Página ${context.pageNumber} de ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
            ),
          ],
        ),
      ),
      build: (context) => [
        // Cabeçalho corporativo
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          decoration: pw.BoxDecoration(
            color: _pdfDarkHeader,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'PLANTÃO LEGAL',
                    style: pw.TextStyle(
                      color: const PdfColor.fromInt(0xFF93C5FD),
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      letterSpacing: 1.4,
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  pw.Text(
                    isRh
                        ? 'Relatório Mensal da Equipe (RH)'
                        : 'Relatório Mensal de Jornada',
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    _pdfSafe(monthTitle),
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Emitido em $generatedAt',
                    style: const pw.TextStyle(
                      color: PdfColor.fromInt(0xFFCBD5E1),
                      fontSize: 8,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 14),

        // 4 KPI Cards
        pw.Row(
          children: [
            _kpiBox('HORAS NO MÊS', formatCompactHours(totalHours), _pdfBlue),
            pw.SizedBox(width: 8),
            _kpiBox('PLANTÕES', '${items.length}', _pdfDarkHeader),
            pw.SizedBox(width: 8),
            _kpiBox(
              'MÉDIA SEMANAL',
              _formatHoursMinutes(avgWeekly),
              _pdfDarkHeader,
            ),
            pw.SizedBox(width: 8),
            _kpiBox(
              'SEMANAS > 60H',
              '$weeksOver',
              weeksOver > 0 ? _pdfRed : _pdfGreen,
            ),
          ],
        ),
        pw.SizedBox(height: 12),

        // Card de Bateria Humana / Conformidade NR-17
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: pw.BoxDecoration(
            color: isRh
                ? (weeksOver > 0 ? _pdfSoftRed : _pdfSoftGreen)
                : batterySoftBg,
            borderRadius: pw.BorderRadius.circular(6),
            border: pw.Border.all(
              color: isRh
                  ? (weeksOver > 0 ? _pdfRed : _pdfGreen)
                  : batteryPdfColor,
              width: 0.7,
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      isRh
                          ? 'CONFORMIDADE NR-17 / OMS DA EQUIPE'
                          : 'BATERIA HUMANA ESTIMADA NO MÊS',
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: _pdfMuted,
                        letterSpacing: 0.8,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      isRh
                          ? (weeksOver > 0
                                ? '$weeksOver semana(s) excederam o limite seguro de 60h semanais.'
                                : 'Todas as semanas analisadas estão dentro do limite seguro de 60h (NR-17 / OMS).')
                          : 'Carga média de ${_formatHoursMinutes(avgWeekly)}/semana | Limite seguro: 60h semanais (NR-17 / OMS).',
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        color: _pdfDarkHeader,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 10),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: pw.BoxDecoration(
                  color: isRh
                      ? (weeksOver > 0 ? _pdfRed : _pdfGreen)
                      : batteryPdfColor,
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Text(
                  isRh
                      ? (weeksOver > 0 ? 'ATENÇÃO NR-17' : 'NR-17 OK')
                      : '${battery.percent}% ${battery.label}',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 9,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),

        // Alertas de jornada detectados
        if (monthRiskAlerts.isNotEmpty) ...[
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _pdfSoftRed,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfRed, width: 0.6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'ALERTAS DE JORNADA E ESCALA DETECTADOS',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: _pdfRed,
                    letterSpacing: 0.6,
                  ),
                ),
                pw.SizedBox(height: 4),
                ...monthRiskAlerts
                    .take(6)
                    .map(
                      (alert) => pw.Padding(
                        padding: const pw.EdgeInsets.only(bottom: 3),
                        child: pw.Text(
                          '- [${_pdfSafe(alert.badgeLabel)}] ${_pdfSafe(alert.title)}: ${_pdfSafe(alert.description)}',
                          style: const pw.TextStyle(
                            fontSize: 8.5,
                            color: _pdfDarkHeader,
                          ),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],

        // Resumo por Trabalho / Contrato (Empregado)
        if (contractSummary.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _sectionTitle('RESUMO POR TRABALHO / CONTRATO'),
          pw.SizedBox(height: 6),
          _styledTable(
            headers: const [
              'Trabalho / Local',
              'Cargo / Função',
              'Limite Sem.',
              'Horas Mês',
              'Plantões',
            ],
            columnWidths: const {
              0: pw.FlexColumnWidth(3.0),
              1: pw.FlexColumnWidth(2.0),
              2: pw.FixedColumnWidth(68),
              3: pw.FixedColumnWidth(68),
              4: pw.FixedColumnWidth(58),
            },
            alignments: const {
              2: pw.Alignment.center,
              3: pw.Alignment.center,
              4: pw.Alignment.center,
            },
            rows: contractSummary
                .map(
                  (entry) => [
                    _pdfSafe(entry.contract.institution),
                    _pdfSafe(entry.contract.role),
                    '${entry.contract.weeklyLimitHours.toStringAsFixed(0)}h',
                    formatCompactHours(entry.hours),
                    '${entry.count}',
                  ],
                )
                .toList(),
          ),
        ],

        // Fechamento por funcionário (RH)
        if (isRh && workloads.isNotEmpty) ...[
          pw.SizedBox(height: 14),
          _sectionTitle('FECHAMENTO POR FUNCIONÁRIO'),
          pw.SizedBox(height: 6),
          _styledTable(
            headers: const [
              'Funcionário',
              'Previsto (h)',
              'Trabalhado (h)',
              'Saldo (h)',
              'Plantões',
            ],
            columnWidths: const {
              0: pw.FlexColumnWidth(3.2),
              1: pw.FixedColumnWidth(72),
              2: pw.FixedColumnWidth(78),
              3: pw.FixedColumnWidth(64),
              4: pw.FixedColumnWidth(58),
            },
            alignments: const {
              1: pw.Alignment.center,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
              4: pw.Alignment.center,
            },
            rows: workloads
                .map(
                  (entry) => [
                    _pdfSafe(entry.employee.name),
                    entry.workload.expectedHours.toStringAsFixed(1),
                    entry.workload.workedHours.toStringAsFixed(1),
                    '${entry.workload.balanceHours >= 0 ? '+' : ''}${entry.workload.balanceHours.toStringAsFixed(1)}',
                    '${entry.workload.shiftCount}',
                  ],
                )
                .toList(),
          ),
        ],

        // Detalhamento dos Plantões
        pw.SizedBox(height: 14),
        _sectionTitle('DETALHAMENTO DOS PLANTÕES'),
        pw.SizedBox(height: 6),
        if (items.isEmpty)
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              color: _pdfRowAlt,
              borderRadius: pw.BorderRadius.circular(6),
              border: pw.Border.all(color: _pdfBorder, width: 0.6),
            ),
            child: pw.Text(
              'Nenhum plantão registrado neste mês.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 9.5, color: _pdfMuted),
            ),
          )
        else
          _styledTable(
            headers: isRh
                ? const [
                    'Data',
                    'Funcionário',
                    'Trabalho',
                    'Atividade',
                    'Início',
                    'Fim',
                    'Intervalo',
                    'Efetivas',
                  ]
                : const [
                    'Data',
                    'Trabalho / Local',
                    'Atividade',
                    'Início',
                    'Fim',
                    'Intervalo',
                    'Efetivas',
                  ],
            columnWidths: isRh
                ? const {
                    0: pw.FixedColumnWidth(58),
                    1: pw.FlexColumnWidth(1.8),
                    2: pw.FlexColumnWidth(2.0),
                    3: pw.FlexColumnWidth(1.4),
                    4: pw.FixedColumnWidth(38),
                    5: pw.FixedColumnWidth(38),
                    6: pw.FixedColumnWidth(66),
                    7: pw.FixedColumnWidth(46),
                  }
                : const {
                    0: pw.FixedColumnWidth(64),
                    1: pw.FlexColumnWidth(2.8),
                    2: pw.FlexColumnWidth(1.5),
                    3: pw.FixedColumnWidth(42),
                    4: pw.FixedColumnWidth(42),
                    5: pw.FixedColumnWidth(72),
                    6: pw.FixedColumnWidth(50),
                  },
            alignments: isRh
                ? const {
                    0: pw.Alignment.center,
                    4: pw.Alignment.center,
                    5: pw.Alignment.center,
                    6: pw.Alignment.center,
                    7: pw.Alignment.centerRight,
                  }
                : const {
                    0: pw.Alignment.center,
                    3: pw.Alignment.center,
                    4: pw.Alignment.center,
                    5: pw.Alignment.center,
                    6: pw.Alignment.centerRight,
                  },
            rows: items.map((item) {
              final interval =
                  item.intervalStart == null || item.intervalEnd == null
                  ? 'Sem pausa'
                  : '${DateFormat('HH:mm').format(item.intervalStart!)} - ${DateFormat('HH:mm').format(item.intervalEnd!)}';
              final contractLabel =
                  item.contractName != null &&
                      item.contractName!.trim().isNotEmpty
                  ? _pdfSafe(item.contractName!.trim())
                  : 'Principal';
              return isRh
                  ? [
                      DateFormat('dd/MM/yyyy').format(item.date),
                      _pdfSafe(item.employeeName ?? 'Sem vínculo'),
                      contractLabel,
                      _pdfSafe(item.activity),
                      DateFormat('HH:mm').format(item.start),
                      DateFormat('HH:mm').format(item.end),
                      interval,
                      formatCompactHours(item.effectiveHours),
                    ]
                  : [
                      DateFormat('dd/MM/yyyy').format(item.date),
                      contractLabel,
                      _pdfSafe(item.activity),
                      DateFormat('HH:mm').format(item.start),
                      DateFormat('HH:mm').format(item.end),
                      interval,
                      formatCompactHours(item.effectiveHours),
                    ];
            }).toList(),
          ),
      ],
    ),
  );

  return pdf.save();
}

pw.Widget _kpiBox(String label, String value, PdfColor valueColor) =>
    pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: pw.BoxDecoration(
          color: _pdfRowAlt,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(color: _pdfBorder, width: 0.6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              label,
              style: pw.TextStyle(
                fontSize: 7.5,
                fontWeight: pw.FontWeight.bold,
                color: _pdfMuted,
                letterSpacing: 0.5,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              value,
              style: pw.TextStyle(
                fontSize: 13,
                fontWeight: pw.FontWeight.bold,
                color: valueColor,
              ),
            ),
          ],
        ),
      ),
    );

pw.Widget _sectionTitle(String text) => pw.Text(
  text,
  style: pw.TextStyle(
    fontSize: 9.5,
    fontWeight: pw.FontWeight.bold,
    color: _pdfNavyTable,
    letterSpacing: 0.8,
  ),
);

pw.Widget _styledTable({
  required List<String> headers,
  required List<List<String>> rows,
  required Map<int, pw.TableColumnWidth> columnWidths,
  Map<int, pw.Alignment> alignments = const {},
}) {
  return pw.Table(
    border: pw.TableBorder.all(color: _pdfBorder, width: 0.5),
    columnWidths: columnWidths,
    defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
    children: [
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _pdfNavyTable),
        children: [
          for (var i = 0; i < headers.length; i++)
            pw.Container(
              alignment: alignments[i] ?? pw.Alignment.centerLeft,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 6,
                vertical: 6,
              ),
              child: pw.Text(
                headers[i],
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
      for (var r = 0; r < rows.length; r++)
        pw.TableRow(
          decoration: pw.BoxDecoration(
            color: r.isEven ? PdfColors.white : _pdfRowAlt,
          ),
          children: [
            for (var c = 0; c < rows[r].length; c++)
              pw.Container(
                alignment: alignments[c] ?? pw.Alignment.centerLeft,
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 6,
                ),
                child: pw.Text(
                  rows[r][c],
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: _pdfDarkHeader,
                  ),
                ),
              ),
          ],
        ),
    ],
  );
}

String _csvCell(String value) {
  final escaped = value.replaceAll('"', '""');
  if (escaped.contains(';') ||
      escaped.contains('\n') ||
      escaped.contains('\r') ||
      escaped.contains('"')) {
    return '"$escaped"';
  }
  return escaped;
}

String _csvRow(List<String> values) => values.map(_csvCell).join(';');

/// Gera arquivo CSV compatível com Microsoft Excel em português (UTF-8 com BOM
/// e delimitador ';') contendo resumo do mês, contratos e todos os plantões.
String buildMonthlyReportCsv({
  required DateTime month,
  required List<Plantao> allRecords,
  required List<Employee> employees,
  required List<WorkContract> contracts,
  required bool isRh,
}) {
  final items =
      allRecords
          .where(
            (item) =>
                item.deletedAt == null &&
                item.date.year == month.year &&
                item.date.month == month.month,
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));

  final totalHours = items.fold(0.0, (sum, item) => sum + item.effectiveHours);
  final days = _daysInMonth(month.year, month.month);
  final avgWeekly = totalHours / (days / 7);
  final reportEmployees = items.map((item) => item.employeeId).toSet();
  final battery = calculateHumanBatterySnapshot(
    avgWeekly,
    fatigue: reportEmployees.length <= 1
        ? calculateMonthlyAverageWeeklyFatigue(
            records: allRecords,
            month: month,
            employeeId: reportEmployees.isEmpty ? null : reportEmployees.first,
          )
        : FatigueBreakdown.empty,
  );
  final weeksOver = _weeksOverLimit(items);
  final monthTitle = _capitalizeLabel(
    DateFormat('MMMM yyyy', 'pt_BR').format(month),
  );

  final lines = <String>[
    _csvRow(['Plantão Legal - Relatório Mensal', monthTitle]),
    _csvRow([
      'Total de horas no mês',
      totalHours.toStringAsFixed(2).replaceAll('.', ','),
      'Plantões',
      '${items.length}',
      'Média semanal (h)',
      avgWeekly.toStringAsFixed(2).replaceAll('.', ','),
      'Semanas > 60h',
      '$weeksOver',
    ]),
    if (!isRh)
      _csvRow([
        'Bateria Humana estimada',
        '${battery.percent}%',
        'Status',
        battery.label,
      ]),
    '',
  ];

  final activeContracts = contracts.where((c) => c.active).toList();
  if (!isRh && activeContracts.isNotEmpty) {
    lines.add(_csvRow(['RESUMO POR TRABALHO / CONTRATO']));
    lines.add(
      _csvRow([
        'Trabalho',
        'Cargo',
        'Limite semanal (h)',
        'Horas no mês',
        'Plantões',
      ]),
    );
    for (final contract in activeContracts) {
      final contractItems = items
          .where((item) => item.contractId == contract.id)
          .toList();
      final contractHours = contractItems.fold(
        0.0,
        (sum, item) => sum + item.effectiveHours,
      );
      lines.add(
        _csvRow([
          contract.institution,
          contract.role,
          contract.weeklyLimitHours.toStringAsFixed(0),
          contractHours.toStringAsFixed(2).replaceAll('.', ','),
          '${contractItems.length}',
        ]),
      );
    }
    lines.add('');
  }

  if (isRh && employees.isNotEmpty) {
    lines.add(_csvRow(['FECHAMENTO POR FUNCIONÁRIO']));
    lines.add(
      _csvRow([
        'Funcionário',
        'Previsto (h)',
        'Trabalhado (h)',
        'Saldo (h)',
        'Plantões',
      ]),
    );
    for (final employee in employees) {
      final workload = calculateEmployeeMonthlyWorkload(
        employee: employee,
        records: allRecords,
        month: month,
      );
      lines.add(
        _csvRow([
          employee.name,
          workload.expectedHours.toStringAsFixed(2).replaceAll('.', ','),
          workload.workedHours.toStringAsFixed(2).replaceAll('.', ','),
          workload.balanceHours.toStringAsFixed(2).replaceAll('.', ','),
          '${workload.shiftCount}',
        ]),
      );
    }
    lines.add('');
  }

  lines.add(_csvRow(['DETALHAMENTO DOS PLANTÕES']));
  lines.add(
    _csvRow(
      isRh
          ? const [
              'Data',
              'Funcionário',
              'Trabalho',
              'Atividade',
              'Início',
              'Fim',
              'Intervalo',
              'Horas efetivas',
            ]
          : const [
              'Data',
              'Trabalho',
              'Atividade',
              'Início',
              'Fim',
              'Intervalo',
              'Horas efetivas',
            ],
    ),
  );

  for (final item in items) {
    final interval = item.intervalStart == null || item.intervalEnd == null
        ? 'Sem pausa'
        : '${DateFormat('HH:mm').format(item.intervalStart!)} - ${DateFormat('HH:mm').format(item.intervalEnd!)}';
    final contractLabel =
        item.contractName != null && item.contractName!.trim().isNotEmpty
        ? item.contractName!.trim()
        : 'Principal';
    final hoursBr = item.effectiveHours.toStringAsFixed(2).replaceAll('.', ',');
    lines.add(
      _csvRow(
        isRh
            ? [
                DateFormat('dd/MM/yyyy').format(item.date),
                item.employeeName ?? 'Sem vínculo',
                contractLabel,
                item.activity,
                DateFormat('HH:mm').format(item.start),
                DateFormat('HH:mm').format(item.end),
                interval,
                hoursBr,
              ]
            : [
                DateFormat('dd/MM/yyyy').format(item.date),
                contractLabel,
                item.activity,
                DateFormat('HH:mm').format(item.start),
                DateFormat('HH:mm').format(item.end),
                interval,
                hoursBr,
              ],
      ),
    );
  }

  return '\uFEFF${lines.join('\r\n')}';
}
