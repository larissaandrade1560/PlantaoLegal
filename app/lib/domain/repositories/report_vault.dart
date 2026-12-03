import 'dart:typed_data';

/// Metadados de um relatório guardado cifrado no aparelho.
class StoredReport {
  const StoredReport({
    required this.id,
    required this.filename,
    required this.createdAt,
    required this.sizeBytes,
  });

  final String id;
  final String filename;
  final DateTime createdAt;
  final int sizeBytes;
}

/// Contrato (camada de domínio) do cofre de relatórios locais.
///
/// Compromisso do estudo de caso: o relatório é gerado localmente e não é
/// guardado nem sincronizado sem criptografia.
abstract class ReportVault {
  Future<StoredReport> save({
    required String filename,
    required Uint8List bytes,
  });
  Future<List<StoredReport>> list();
  Future<Uint8List> open(String id);
}

/// Onde a chave AES fica guardada (Android Keystore em produção).
abstract class ReportKeyStore {
  Future<String?> readKey();
  Future<void> writeKey(String base64Key);
}
