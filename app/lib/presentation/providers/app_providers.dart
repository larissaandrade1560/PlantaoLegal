import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/aes_report_vault.dart';
import '../../domain/entities/exhaustion_forecast.dart';
import '../../domain/repositories/report_vault.dart';
import '../../domain/usecases/forecast_exhaustion.dart';
import '../../models/plantao.dart';

/// Relógio injetável (os testes fixam a data).
final clockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
  dependencies: const [],
);

/// Plantões do trabalhador exibido. A tela que mostra a previsão fornece a
/// lista com um ProviderScope (override), mantendo a tela desacoplada.
final shiftRecordsProvider = Provider<List<Plantao>>(
  (ref) => const [],
  dependencies: const [],
);

final forecastExhaustionUseCaseProvider = Provider<ForecastExhaustion>(
  (ref) => const ForecastExhaustion(),
);

/// Previsão de exaustão das próximas 2 semanas, recalculada quando os
/// plantões mudam.
final exhaustionForecastProvider = Provider<ExhaustionForecast>((ref) {
  final records = ref.watch(shiftRecordsProvider);
  final now = ref.watch(clockProvider)();
  return ref.watch(forecastExhaustionUseCaseProvider)(
    records: records,
    now: now,
  );
}, dependencies: [shiftRecordsProvider, clockProvider]);

/// Cofre dos relatórios locais cifrados (AES-256-GCM).
final reportKeyStoreProvider = Provider<ReportKeyStore>(
  (ref) => SecureReportKeyStore(),
);

final reportVaultProvider = Provider<ReportVault>(
  (ref) => AesReportVault(keyStore: ref.watch(reportKeyStoreProvider)),
);
