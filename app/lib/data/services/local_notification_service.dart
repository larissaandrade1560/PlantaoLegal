import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../domain/entities/plantao.dart';
import 'notification_service.dart';

/// Notificações locais nativas (Android) com flutter_local_notifications.
///
/// O agendamento é feito pelo AlarmManager do Android, então dispara mesmo
/// com o app fechado; os receivers declarados no AndroidManifest reagendam
/// tudo após reiniciar o aparelho (configuração nativa de background).
class LocalNotificationService implements NotificationService {
  LocalNotificationService([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _pronto = false;

  static const _idAlertaSemanal = 6000;

  static const _canalAlerta = AndroidNotificationDetails(
    'alerta_fadiga',
    'Alerta de fadiga',
    channelDescription: 'Aviso diário às 20h quando a semana passa de 60h.',
    importance: Importance.high,
    priority: Priority.high,
    color: Color(0xFFE5484D),
  );

  static const _canalLembrete = AndroidNotificationDetails(
    'fim_plantao',
    'Fim de plantão',
    channelDescription: 'Lembrete para registrar o fim do plantão.',
    importance: Importance.defaultImportance,
  );

  @override
  Future<void> inicializar() async {
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (e) {
      tz.setLocalLocation(tz.getLocation('America/Sao_Paulo'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    // Android 13+: pede permissão para exibir notificações.
    await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    _pronto = true;
  }

  /// Próximo horário das 20h (hoje, se ainda não passou; senão amanhã).
  static tz.TZDateTime proximas20h(tz.TZDateTime agora) {
    var alvo = tz.TZDateTime(tz.local, agora.year, agora.month, agora.day, 20);
    if (!alvo.isAfter(agora)) {
      alvo = tz.TZDateTime(
        tz.local,
        agora.year,
        agora.month,
        agora.day + 1,
        20,
      );
    }
    return alvo;
  }

  @override
  Future<void> atualizarAlertaSemanal({
    required bool acimaDoLimite,
    required double horas,
  }) async {
    if (!_pronto) return;
    await _plugin.cancel(id: _idAlertaSemanal);
    if (!acimaDoLimite) return;
    try {
      await _plugin.zonedSchedule(
        id: _idAlertaSemanal,
        title: 'Risco de fadiga: ${horas.round()}h nesta semana',
        body:
            'Você passou do limite seguro de 60h semanais (NR-17 / OMS). '
            'Priorize o descanso antes do próximo plantão.',
        scheduledDate: proximas20h(tz.TZDateTime.now(tz.local)),
        notificationDetails: const NotificationDetails(android: _canalAlerta),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        // Repete todos os dias às 20h até ser cancelado (carga < 60h).
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (e) {
      debugPrint('Falha ao agendar alerta semanal: $e');
    }
  }

  int _idLembrete(String plantaoId) => plantaoId.hashCode & 0x3FFFFFFF;

  @override
  Future<void> agendarLembreteFim(Plantao plantao) async {
    if (!_pronto) return;
    final quando = tz.TZDateTime.from(plantao.fim, tz.local);
    if (!quando.isAfter(tz.TZDateTime.now(tz.local))) return;
    try {
      await _plugin.zonedSchedule(
        id: _idLembrete(plantao.id),
        title: 'Seu plantão terminou?',
        body:
            'Confirme o horário de saída no Plantão Legal para manter a '
            'bateria e o relatório corretos.',
        scheduledDate: quando,
        notificationDetails: const NotificationDetails(android: _canalLembrete),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (e) {
      debugPrint('Falha ao agendar lembrete: $e');
    }
  }

  @override
  Future<void> cancelarLembreteFim(String plantaoId) async {
    if (!_pronto) return;
    await _plugin.cancel(id: _idLembrete(plantaoId));
  }
}
