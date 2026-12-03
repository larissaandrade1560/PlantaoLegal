import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:plantaolegal/data/aes_report_vault.dart';
import 'package:plantaolegal/domain/entities/exhaustion_forecast.dart';
import 'package:plantaolegal/domain/usecases/forecast_exhaustion.dart';
import 'package:plantaolegal/models/plantao.dart';
import 'package:plantaolegal/presentation/widgets/exhaustion_forecast_card.dart';

Plantao _shift(String id, DateTime start, int hours) => Plantao(
  id: id,
  date: DateTime(start.year, start.month, start.day),
  start: start,
  end: start.add(Duration(hours: hours)),
  regularHours: hours.toDouble(),
  employeeId: 'e1',
  timeZoneId: 'America/Sao_Paulo',
);

void main() {
  final now = DateTime(2026, 12, 2, 10);
  const forecast = ForecastExhaustion();

  test('previsão: escala leve dá risco baixo nas 2 semanas', () {
    final result = forecast(
      records: [_shift('a', DateTime(2026, 12, 3, 7), 12)],
      now: now,
    );
    expect(result.weeks, hasLength(2));
    expect(result.weeks.first.scheduledHours, 12);
    expect(result.risk, ExhaustionRisk.baixo);
    expect(result.maxProbabilityPercent, lessThan(30));
  });

  test('previsão: 6 plantões de 12h na próxima semana dão risco alto', () {
    final records = [
      for (var d = 7; d < 13; d++)
        _shift('n$d', DateTime(2026, 12, 2 + d, 7), 12),
    ];
    final result = forecast(records: records, now: now);
    final second = result.weeks[1];
    expect(second.scheduledHours, 72);
    expect(second.probabilityPercent, greaterThanOrEqualTo(90));
    expect(result.risk, ExhaustionRisk.alto);
  });

  test(
    'previsão: histórico pesado aumenta a chance mesmo sem escala futura',
    () {
      final history = [
        for (var d = 1; d <= 28; d++)
          _shift('h$d', DateTime(2026, 12, 2 - d, 7), 10),
      ];
      final withHistory = forecast(records: history, now: now);
      final without = forecast(records: const [], now: now);
      expect(withHistory.historicalWeeklyLoad, greaterThan(40));
      expect(
        withHistory.weeks.first.probability,
        greaterThan(without.weeks.first.probability),
      );
    },
  );

  testWidgets('card de previsão usa Riverpod e mostra as 2 semanas', (
    tester,
  ) async {
    await initializeDateFormatting('pt_BR');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExhaustionForecastSection(
            records: [_shift('a', DateTime(2026, 12, 3, 7), 12)],
            now: now,
          ),
        ),
      ),
    );
    expect(find.text('PREVISÃO DE EXAUSTÃO · 2 SEMANAS'), findsOneWidget);
    expect(find.text('02/12–08/12'), findsOneWidget);
    expect(find.text('09/12–15/12'), findsOneWidget);
    expect(find.textContaining('RISCO BAIXO'), findsOneWidget);
  });

  group('cofre de relatórios AES-256-GCM', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('guarda cifrado e abre igual ao original', () async {
      final vault = AesReportVault(keyStore: InMemoryReportKeyStore());
      final original = Uint8List.fromList(utf8.encode('Relatório: 12h, 79%'));
      final info = await vault.save(filename: 'r.csv', bytes: original);

      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(AesReportVault.prefsKey)!;
      expect(raw.contains('Relatório'), isFalse); // não fica em texto puro
      expect(raw.contains(base64Encode(original)), isFalse);

      expect(await vault.open(info.id), original);
      expect((await vault.list()).single.filename, 'r.csv');
    });

    test('rejeita relatório adulterado (MAC do GCM)', () async {
      final vault = AesReportVault(keyStore: InMemoryReportKeyStore());
      final info = await vault.save(
        filename: 'r.pdf',
        bytes: Uint8List.fromList([1, 2, 3, 4, 5]),
      );
      final prefs = await SharedPreferences.getInstance();
      final entries = (jsonDecode(
        prefs.getString(AesReportVault.prefsKey)!,
      ) as List).cast<Map<String, dynamic>>();
      final bytes = base64Decode(entries.first['cipherText'] as String);
      bytes[0] ^= 0xFF;
      entries.first['cipherText'] = base64Encode(bytes);
      await prefs.setString(AesReportVault.prefsKey, jsonEncode(entries));

      await expectLater(vault.open(info.id), throwsA(anything));
    });

    test('mantém no máximo 12 relatórios', () async {
      final vault = AesReportVault(keyStore: InMemoryReportKeyStore());
      for (var i = 0; i < 14; i++) {
        await vault.save(filename: '$i.csv', bytes: Uint8List.fromList([i]));
      }
      expect(await vault.list(), hasLength(12));
    });
  });
}
