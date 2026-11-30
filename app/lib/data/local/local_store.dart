import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Armazenamento local chave/valor (persistência offline-first).
///
/// Os dados ficam no dispositivo e são separados por usuário (prefixo com o
/// UID), então duas contas no mesmo aparelho não enxergam os dados uma da
/// outra.
class LocalStore {
  LocalStore(this._prefs);

  final SharedPreferences _prefs;

  List<Map<String, dynamic>> lerLista(String chave) {
    final raw = _prefs.getString(chave);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();
    } on FormatException {
      return [];
    }
  }

  Future<void> gravarLista(String chave, List<Map<String, dynamic>> itens) =>
      _prefs.setString(chave, jsonEncode(itens));

  Map<String, dynamic>? lerMapa(String chave) {
    final raw = _prefs.getString(chave);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } on FormatException {
      return null;
    }
  }

  Future<void> gravarMapa(String chave, Map<String, dynamic> mapa) =>
      _prefs.setString(chave, jsonEncode(mapa));

  String? lerTexto(String chave) => _prefs.getString(chave);
  Future<void> gravarTexto(String chave, String valor) =>
      _prefs.setString(chave, valor);
  Future<void> remover(String chave) => _prefs.remove(chave);
}
