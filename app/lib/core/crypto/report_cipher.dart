import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Origem da chave de criptografia dos relatórios.
abstract class ReportKeyStore {
  Future<List<int>> obterChave();
}

/// Guarda a chave AES-256 no armazenamento seguro do sistema
/// (Android Keystore). A chave nunca sai do aparelho.
class SecureReportKeyStore implements ReportKeyStore {
  SecureReportKeyStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _nome = 'plantao_legal_report_key_v1';

  @override
  Future<List<int>> obterChave() async {
    final salva = await _storage.read(key: _nome);
    if (salva != null) return base64Decode(salva);
    final rnd = Random.secure();
    final chave = List<int>.generate(32, (_) => rnd.nextInt(256));
    await _storage.write(key: _nome, value: base64Encode(chave));
    return chave;
  }
}

/// Chave fixa: usada somente em testes automatizados.
class MemoryReportKeyStore implements ReportKeyStore {
  MemoryReportKeyStore(this.chave);
  final List<int> chave;
  @override
  Future<List<int>> obterChave() async => chave;
}

/// Criptografia AES-256-GCM dos relatórios guardados no aparelho.
///
/// Compromisso do projeto: o relatório é gerado localmente e nunca é
/// guardado (nem sincronizado) sem criptografia. O formato é
/// `base64(nonce[12] + cifra + mac[16])`.
class ReportCipher {
  ReportCipher(this._keys);

  final ReportKeyStore _keys;
  final _alg = AesGcm.with256bits();

  Future<String> cifrar(List<int> dados) async {
    final chave = SecretKey(await _keys.obterChave());
    final box = await _alg.encrypt(dados, secretKey: chave);
    return base64Encode(box.concatenation());
  }

  Future<List<int>> decifrar(String cifrado) async {
    final chave = SecretKey(await _keys.obterChave());
    final box = SecretBox.fromConcatenation(
      base64Decode(cifrado),
      nonceLength: _alg.nonceLength,
      macLength: _alg.macAlgorithm.macLength,
    );
    return _alg.decrypt(box, secretKey: chave);
  }
}
