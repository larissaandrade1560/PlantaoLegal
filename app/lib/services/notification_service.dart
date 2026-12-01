import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/timezone.dart' as tz;

import '../models/plantao.dart';
import 'battery_service.dart';
import 'schedule_validation_service.dart';
import 'shift_time_calculator.dart';

export 'shift_time_calculator.dart'
    show ensureTimeZonesInitialized, resolveLocalTimeZoneLocation;

const int dailyOverloadNotificationId = 6020;
const int dailyOverloadAlertHour = 20;
const int dailyOverloadAlertMinute = 0;

const String overloadChannelId = 'plantao_legal_overload_daily';
const String overloadChannelName = 'Alerta diário de sobrecarga (> 60h)';
const String overloadChannelDescription =
    'Notificação diária às 20h enquanto a carga horária semanal ultrapassar 60 horas.';

const String shiftEndChannelId = 'plantao_legal_shift_end';
const String shiftEndChannelName = 'Lembrete de fim de plantão';
const String shiftEndChannelDescription =
    'Lembra o trabalhador de conferir e finalizar o registro ao término do plantão.';

/// Calcula o próximo disparo diário às [hour]:[minute] no fuso [location].
tz.TZDateTime nextDailyAlertDateTime({
  required DateTime now,
  required tz.Location location,
  int hour = dailyOverloadAlertHour,
  int minute = dailyOverloadAlertMinute,
}) {
  final localNow = tz.TZDateTime.from(now.toUtc(), location);
  var scheduled = tz.TZDateTime(
    location,
    localNow.year,
    localNow.month,
    localNow.day,
    hour,
    minute,
  );
  if (!scheduled.isAfter(localNow)) {
    scheduled = tz.TZDateTime(
      location,
      localNow.year,
      localNow.month,
      localNow.day + 1,
      hour,
      minute,
    );
  }
  return scheduled;
}

/// Gera um identificador numérico estável para o lembrete de término de um plantão.
int shiftEndNotificationId(String shiftId) {
  var hash = 0;
  for (final codeUnit in shiftId.codeUnits) {
    hash = ((hash * 31) + codeUnit) & 0x3FFFFFFF;
  }
  return 70000 + (hash % 700000);
}

class LocalNotificationState {
  const LocalNotificationState({
    required this.dailyOverloadAlertActive,
    required this.weeklyHours,
    this.nextDailyTrigger,
    this.scheduledShiftEndCount = 0,
  });

  final bool dailyOverloadAlertActive;
  final double weeklyHours;
  final DateTime? nextDailyTrigger;
  final int scheduledShiftEndCount;
}

abstract class NotificationSchedulerBackend {
  Future<void> initialize();

  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  });

  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  });

  Future<void> cancel(int id);
}

class PluginNotificationBackend implements NotificationSchedulerBackend {
  PluginNotificationBackend([FlutterLocalNotificationsPlugin? plugin])
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  bool get _isSupportedPlatform {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  Future<void> initialize() async {
    if (_initialized || !_isSupportedPlatform) return;
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        ),
      );
      await _plugin.initialize(settings: settings);
      if (defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin
            .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin
            >();
        await androidPlugin?.requestNotificationsPermission();
      }
      _initialized = true;
    } catch (_) {
      // Mantém funcionamento seguro caso a plataforma ou permissão indisponível.
    }
  }

  NotificationDetails _details({
    required String channelId,
    required String channelName,
    required String channelDescription,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  Future<void> _zonedScheduleWithFallback({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required NotificationDetails details,
    String? payload,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    if (!_isSupportedPlatform) return;
    if (!_initialized) {
      await initialize();
      if (!_initialized) return;
    }
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: matchDateTimeComponents,
        payload: payload,
      );
    } catch (_) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: scheduledDate,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: matchDateTimeComponents,
          payload: payload,
        );
      } catch (_) {
        // Nunca interrompe o salvamento offline de plantões por erro de agendamento nativo.
      }
    }
  }

  @override
  Future<void> scheduleDaily({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    await _zonedScheduleWithFallback(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      details: _details(
        channelId: channelId,
        channelName: channelName,
        channelDescription: channelDescription,
      ),
      payload: payload,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  @override
  Future<void> scheduleOnce({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDate,
    required String channelId,
    required String channelName,
    required String channelDescription,
    String? payload,
  }) async {
    await _zonedScheduleWithFallback(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      details: _details(
        channelId: channelId,
        channelName: channelName,
        channelDescription: channelDescription,
      ),
      payload: payload,
    );
  }

  @override
  Future<void> cancel(int id) async {
    if (!_isSupportedPlatform) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {
      // Ignora falhas de cancelamento quando não há permissão ou canal ativo.
    }
  }
}

/// Gerencia as notificações locais do Plantão Legal:
/// 1. Alerta recorrente todos os dias às 20h enquanto a carga semanal > 60h;
/// 2. Cancelamento automático assim que a carga semanal voltar para <= 60h;
/// 3. Lembretes locais no fim dos plantões futuros/em andamento.
class LocalNotificationService {
  LocalNotificationService({
    NotificationSchedulerBackend? backend,
    tz.Location? location,
  }) : _backend = backend ?? PluginNotificationBackend(),
       _customLocation = location;

  static final LocalNotificationService instance = LocalNotificationService();

  static const _dailyActiveKey = 'plantao_daily_overload_alert_active';
  static const _shiftEndIdsKey = 'plantao_scheduled_shift_end_ids';

  final NotificationSchedulerBackend _backend;
  final tz.Location? _customLocation;
  bool _initialized = false;

  tz.Location _resolveLocation(DateTime reference) {
    if (_customLocation != null) return _customLocation;
    final resolved = resolveLocalTimeZoneLocation(reference: reference);
    tz.setLocalLocation(resolved);
    return resolved;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _resolveLocation(DateTime.now());
    await _backend.initialize();
    _initialized = true;
  }

  Future<LocalNotificationState> syncForEmployee({
    required String employeeId,
    required List<Plantao> records,
    DateTime? now,
    double weeklyLimitHours = weeklySafeLimitHours,
  }) async {
    final referenceNow = now ?? DateTime.now();
    final location = _resolveLocation(referenceNow);
    if (!_initialized) {
      await _backend.initialize();
      _initialized = true;
    }

    final battery = calculateEmployeeWeeklyBattery(
      employeeId: employeeId,
      records: records,
      referenceDate: referenceNow,
      weeklyLimitHours: weeklyLimitHours,
    );

    DateTime? nextDailyTrigger;
    final isOverloaded = battery.weeklyHours > weeklyLimitHours;

    if (isOverloaded) {
      final scheduledDaily = nextDailyAlertDateTime(
        now: referenceNow,
        location: location,
      );
      nextDailyTrigger = scheduledDaily;
      await _backend.scheduleDaily(
        id: dailyOverloadNotificationId,
        title: 'Alerta de Fadiga (> ${weeklyLimitHours.toInt()}h na semana)',
        body:
            'Você acumulou ${formatCompactHours(battery.weeklyHours)} nesta semana '
            '(limite seguro NR-17/OMS: ${weeklyLimitHours.toInt()}h). '
            'Reduza sua carga horária e priorize seu descanso.',
        scheduledDate: scheduledDaily,
        channelId: overloadChannelId,
        channelName: overloadChannelName,
        channelDescription: overloadChannelDescription,
        payload: 'daily_overload_alert',
      );
    } else {
      await _backend.cancel(dailyOverloadNotificationId);
    }

    final horizonEnd = referenceNow.add(const Duration(days: 14));
    final upcomingShifts = records.where((shift) {
      if (shift.deletedAt != null || shift.employeeId != employeeId) {
        return false;
      }
      final realEnd = shiftRealEnd(shift);
      return realEnd.isAfter(referenceNow) && !realEnd.isAfter(horizonEnd);
    }).toList()
      ..sort((a, b) => shiftRealEnd(a).compareTo(shiftRealEnd(b)));

    final selectedUpcoming = upcomingShifts.take(20).toList();
    final nextShiftIds = <int>{};

    for (final shift in selectedUpcoming) {
      final notificationId = shiftEndNotificationId(shift.id);
      nextShiftIds.add(notificationId);
      final realEnd = shiftRealEnd(shift);
      final scheduledEnd = tz.TZDateTime.from(realEnd.toUtc(), location);
      final locationLabel =
          (shift.contractName != null && shift.contractName!.trim().isNotEmpty)
          ? shift.contractName!.trim()
          : shift.activity;
      await _backend.scheduleOnce(
        id: notificationId,
        title: 'Fim de plantão — confirme seu registro',
        body:
            'Seu plantão em $locationLabel terminou às '
            '${DateFormat('HH:mm').format(realEnd)}. '
            'Confira horários e intervalo no Plantão Legal.',
        scheduledDate: scheduledEnd,
        channelId: shiftEndChannelId,
        channelName: shiftEndChannelName,
        channelDescription: shiftEndChannelDescription,
        payload: 'shift_end:${shift.id}',
      );
    }

    await _reconcilePersistedState(
      dailyActive: isOverloaded,
      activeShiftEndIds: nextShiftIds,
    );

    return LocalNotificationState(
      dailyOverloadAlertActive: isOverloaded,
      weeklyHours: battery.weeklyHours,
      nextDailyTrigger: nextDailyTrigger,
      scheduledShiftEndCount: nextShiftIds.length,
    );
  }

  Future<void> cancelAllScheduled() async {
    await _backend.cancel(dailyOverloadNotificationId);
    try {
      final preferences = await SharedPreferences.getInstance();
      final storedIds = preferences.getStringList(_shiftEndIdsKey) ?? const [];
      for (final rawId in storedIds) {
        final parsed = int.tryParse(rawId);
        if (parsed != null) {
          await _backend.cancel(parsed);
        }
      }
      await preferences.setBool(_dailyActiveKey, false);
      await preferences.setStringList(_shiftEndIdsKey, const []);
    } catch (_) {
      // Ignora em ambientes sem SharedPreferences inicializado.
    }
  }

  Future<void> _reconcilePersistedState({
    required bool dailyActive,
    required Set<int> activeShiftEndIds,
  }) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final previousIds =
          (preferences.getStringList(_shiftEndIdsKey) ?? const [])
              .map(int.tryParse)
              .whereType<int>()
              .toSet();
      for (final staleId in previousIds.difference(activeShiftEndIds)) {
        await _backend.cancel(staleId);
      }
      await preferences.setBool(_dailyActiveKey, dailyActive);
      await preferences.setStringList(
        _shiftEndIdsKey,
        activeShiftEndIds.map((id) => '$id').toList(),
      );
    } catch (_) {
      // Ignora em ambientes de teste sem SharedPreferences inicializado.
    }
  }
}
