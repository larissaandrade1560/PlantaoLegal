import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/repositories/report_vault.dart';

/// Chave guardada no armazenamento seguro do sistema
/// (Android Keystore / iOS Keychain / WebCrypto no navegador).
class SecureReportKeyStore implements ReportKeyStore {
  SecureReportKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _keyName = 'plantao_legal_report_key_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _keyName);

  @override
  Future<void> writeKey(String base64Key) =>
      _storage.write(key: _keyName, value: base64Key);
}

/// Chave em memória, usada nos testes automatizados.
class InMemoryReportKeyStore implements ReportKeyStore {
  String? _key;

  @override
  Future<String?> readKey() async => _key;

  @override
  Future<void> writeKey(String base64Key) async => _key = base64Key;
}

/// Implementação (camada de dados) do cofre: AES-256-GCM.
///
/// Cada relatório é cifrado com a mesma chave de 256 bits e um nonce
/// aleatório de 12 bytes; o MAC do GCM detecta qualquer adulteração.
/// Só o texto cifrado fica no aparelho (SharedPreferences); a chave fica
/// no armazenamento seguro do sistema.
class AesReportVault implements ReportVault {
  AesReportVault({required this.keyStore, this.maxReports = 12});

  static const prefsKey = 'encrypted_reports_v1';
  final ReportKeyStore keyStore;
  final int maxReports;
  final AesGcm _algorithm = AesGcm.with256bits();

  Future<SecretKey> _key() async {
    final stored = await keyStore.readKey();
    if (stored != null && stored.isNotEmpty) {
      return SecretKey(base64Decode(stored));
    }
    final key = await _algorithm.newSecretKey();
    await keyStore.writeKey(base64Encode(await key.extractBytes()));
    return key;
  }

  Future<List<Map<String, dynamic>>> _entries() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  Future<void> _saveEntries(List<Map<String, dynamic>> entries) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(prefsKey, jsonEncode(entries));
  }

  StoredReport _info(Map<String, dynamic> e) => StoredReport(
    id: e['id'] as String,
    filename: e['filename'] as String,
    createdAt: DateTime.parse(e['createdAt'] as String),
    sizeBytes: e['size'] as int,
  );

  @override
  Future<StoredReport> save({
    required String filename,
    required Uint8List bytes,
  }) async {
    final box = await _algorithm.encrypt(bytes, secretKey: await _key());
    final now = DateTime.now();
    final entry = <String, dynamic>{
      'id': '${now.microsecondsSinceEpoch}',
      'filename': filename,
      'createdAt': now.toIso8601String(),
      'size': bytes.length,
      'nonce': base64Encode(box.nonce),
      'cipherText': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    };
    final entries = await _entries()
      ..insert(0, entry);
    if (entries.length > maxReports) {
      entries.removeRange(maxReports, entries.length);
    }
    await _saveEntries(entries);
    return _info(entry);
  }

  @override
  Future<List<StoredReport>> list() async =>
      (await _entries()).map(_info).toList();

  @override
  Future<Uint8List> open(String id) async {
    final entry = (await _entries()).firstWhere(
      (e) => e['id'] == id,
      orElse: () => throw StateError('Relatório $id não encontrado.'),
    );
    final box = SecretBox(
      base64Decode(entry['cipherText'] as String),
      nonce: base64Decode(entry['nonce'] as String),
      mac: Mac(base64Decode(entry['mac'] as String)),
    );
    final clear = await _algorithm.decrypt(box, secretKey: await _key());
    return Uint8List.fromList(clear);
  }
}
