import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:plantaolegal/core/crypto/report_cipher.dart';
import 'package:plantaolegal/data/local/local_store.dart';
import 'package:plantaolegal/data/repositories/local_first_jornada_repository.dart';
import 'package:plantaolegal/data/services/report_service.dart';
import 'package:plantaolegal/data/sync/sync_queue.dart';
import 'package:plantaolegal/domain/entities/contrato.dart';
import 'package:plantaolegal/domain/services/monthly_stats.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fakes.dart';

void main() {
  late LocalStore store;

  setUpAll(() => initializeDateFormatting('pt_BR'));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = LocalStore(await SharedPreferences.getInstance());
  });

  group('Persistência offline-first e fila de sincronização', () {
    test('salva localmente e enfileira sem rede; coalesce edições', () async {
      final fila = SyncQueue(store, 'u1');
      final repo = LocalFirstJornadaRepository(
        store: store,
        uid: 'u1',
        fila: fila,
      );
      final p = plantao(
        'p1',
        DateTime(2026, 10, 1, 7),
        DateTime(2026, 10, 1, 19),
      );
      await repo.salvarPlantao(p);
      await repo.salvarPlantao(p.copyWith(fim: DateTime(2026, 10, 1, 20)));

      expect(repo.plantoes(), hasLength(1));
      expect(repo.plantoes().single.horas, 13);
      expect(fila.tamanho, 1, reason: 'duas edições viram uma operação');

      await repo.excluirPlantao('p1');
      expect(repo.plantoes(), isEmpty);
      expect(fila.pendentes.single.payload['deleted'], isTrue);
    });

    test('falha de envio aplica backoff e reenvia depois', () async {
      final fila = SyncQueue(store, 'u1');
      final remoto = FakeRemote()..falharProximas = 1;
      await fila.enfileirar('plantoes', 'p1', {'id': 'p1', 'updatedAt': 1});

      final t0 = DateTime(2026, 10, 1, 12);
      final r1 = await fila.processar(remoto, agora: t0);
      expect(r1.falhas, 1);
      expect(fila.tamanho, 1);
      expect(fila.pendentes.single.tentativas, 1);

      // Antes do backoff (5s) não tenta de novo.
      await fila.processar(remoto, agora: t0.add(const Duration(seconds: 2)));
      expect(remoto.chamadas, 1);

      final r2 = await fila.processar(
        remoto,
        agora: t0.add(const Duration(seconds: 6)),
      );
      expect(r2.enviados, 1);
      expect(fila.tamanho, 0);
      expect(remoto.docs.containsKey('plantoes/p1'), isTrue);
      expect(SyncQueue.calcularBackoff(20), SyncQueue.backoffMaximo);
    });

    test('mescla dados remotos: última escrita vence', () async {
      final fila = SyncQueue(store, 'u1');
      final repo = LocalFirstJornadaRepository(
        store: store,
        uid: 'u1',
        fila: fila,
      );
      final remoto = plantao(
        'r1',
        DateTime(2026, 10, 2, 7),
        DateTime(2026, 10, 2, 13),
      ).copyWith(updatedAt: DateTime.utc(2026, 10, 3));
      await repo.aplicarRemoto(kColecaoPlantoes, [remoto.toMap()]);
      expect(repo.plantoes().single.id, 'r1');

      final antigo = remoto.copyWith(
        fim: DateTime(2026, 10, 2, 19),
        updatedAt: DateTime.utc(2026, 10, 1),
      );
      await repo.aplicarRemoto(kColecaoPlantoes, [antigo.toMap()]);
      expect(repo.plantoes().single.horas, 6, reason: 'versão antiga ignorada');
    });
  });

  group('Relatórios locais', () {
    test(
      'criptografia AES-GCM: ida e volta e detecção de adulteração',
      () async {
        final cipher = ReportCipher(MemoryReportKeyStore(List.filled(32, 7)));
        final original = utf8.encode('%PDF-1.4 relatório confidencial');
        final cifrado = await cipher.cifrar(original);
        expect(cifrado, isNot(contains('confidencial')));
        expect(await cipher.decifrar(cifrado), original);

        final bytes = base64Decode(cifrado);
        bytes[bytes.length - 20] ^= 0xFF;
        await expectLater(
          cipher.decifrar(base64Encode(bytes)),
          throwsA(anything),
        );
      },
    );

    test('CSV para Excel com BOM, separador ; e todos os plantões', () {
      final c = Contrato(
        id: 'c1',
        instituicao: 'Hospital A',
        cargaHorariaSemanal: 40,
        limiteSemanal: 60,
        remuneracao: 0,
        tipoRemuneracao: TipoRemuneracao.porHora,
        updatedAt: DateTime.utc(2026),
      );
      final ps = [
        plantao('a', DateTime(2026, 10, 1, 7), DateTime(2026, 10, 1, 19)),
        plantao('b', DateTime(2026, 10, 3, 19), DateTime(2026, 10, 4, 7)),
      ];
      final est = EstatisticasMensais.calcular(
        todos: ps,
        contratos: [c],
        mes: DateTime(2026, 10),
      );
      final csv = const ReportService().gerarCsv(est, [c]);
      final linhas = csv.split('\r\n');
      expect(csv.startsWith('﻿'), isTrue);
      expect(linhas.first, contains('Data;Inicio;Fim'));
      expect(linhas.where((l) => l.contains('Hospital A')), hasLength(2));
      expect(csv, contains('Horas no mes;24,00'));
    });
  });
}
