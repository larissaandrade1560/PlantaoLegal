import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// Abstração de conectividade: o app só sincroniza com Wi-Fi.
abstract class ConnectivityService {
  Future<bool> temWifi();
  Stream<bool> get wifiStream;
}

class ConnectivityPlusService implements ConnectivityService {
  ConnectivityPlusService([Connectivity? c]) : _c = c ?? Connectivity();

  final Connectivity _c;

  /// Wi-Fi (ou cabo). Dados móveis NÃO sincronizam. No navegador (prévia
  /// web) qualquer conexão é aceita, pois a API web não distingue o tipo.
  static bool _permitido(List<ConnectivityResult> r) {
    if (kIsWeb) return r.any((e) => e != ConnectivityResult.none);
    return r.contains(ConnectivityResult.wifi) ||
        r.contains(ConnectivityResult.ethernet);
  }

  @override
  Future<bool> temWifi() async {
    try {
      return _permitido(await _c.checkConnectivity());
    } catch (_) {
      return false;
    }
  }

  @override
  Stream<bool> get wifiStream => _c.onConnectivityChanged.map(_permitido);
}
