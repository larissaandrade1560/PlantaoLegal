import 'package:timezone/timezone.dart' as tz;

import '../models/jornada.dart';
import 'shift_time_calculator.dart';

class NightHours {
  const NightHours({required this.clock, required this.reduced});

  final Duration clock;
  final Duration reduced;
}

NightHours calculateNightHours({
  required DateTime start,
  required DateTime end,
  DateTime? intervalStart,
  DateTime? intervalEnd,
  required Jornada jornada,
  String? timeZoneId,
}) {
  if ((intervalStart == null) != (intervalEnd == null)) {
    throw ArgumentError('O intervalo precisa ter início e fim.');
  }
  if (jornada.nightHourMinutes <= 0) {
    throw ArgumentError.value(
      jornada.nightHourMinutes,
      'jornada.nightHourMinutes',
      'A duração da hora noturna deve ser maior que zero.',
    );
  }

  final bounds = resolveShiftBounds(
    start: start,
    end: end,
    timeZoneId: timeZoneId,
  );
  final location = timeZoneId != null && timeZoneId.trim().isNotEmpty
      ? resolveLocalTimeZoneLocation(
          preferredTimeZoneId: timeZoneId,
          reference: start,
        )
      : null;

  var clockDuration = location != null
      ? _nightOverlapZoned(bounds.startUtc, bounds.endUtc, jornada, location)
      : _nightOverlap(bounds.wallStart, bounds.wallEnd, jornada);

  if (intervalStart != null && intervalEnd != null) {
    var wallBreakStart = intervalStart;
    var breakStartUtc = wallTimeToUtc(wallBreakStart, timeZoneId: timeZoneId);
    while (breakStartUtc.isBefore(bounds.startUtc) &&
        wallBreakStart.difference(start).inDays.abs() <= 4) {
      final candidate = DateTime(
        wallBreakStart.year,
        wallBreakStart.month,
        wallBreakStart.day + 1,
        wallBreakStart.hour,
        wallBreakStart.minute,
      );
      final candidateUtc = wallTimeToUtc(candidate, timeZoneId: timeZoneId);
      if (!candidateUtc.isAfter(bounds.endUtc)) {
        wallBreakStart = candidate;
        breakStartUtc = candidateUtc;
      } else {
        break;
      }
    }
    var wallBreakEnd = intervalEnd;
    var breakEndUtc = wallTimeToUtc(wallBreakEnd, timeZoneId: timeZoneId);
    while (!breakEndUtc.isAfter(breakStartUtc) &&
        wallBreakEnd.difference(wallBreakStart).inDays.abs() <= 4) {
      wallBreakEnd = DateTime(
        wallBreakEnd.year,
        wallBreakEnd.month,
        wallBreakEnd.day + 1,
        wallBreakEnd.hour,
        wallBreakEnd.minute,
      );
      breakEndUtc = wallTimeToUtc(wallBreakEnd, timeZoneId: timeZoneId);
    }

    if (location != null) {
      final clippedStart = breakStartUtc.isAfter(bounds.startUtc)
          ? breakStartUtc
          : bounds.startUtc;
      final clippedEnd = breakEndUtc.isBefore(bounds.endUtc)
          ? breakEndUtc
          : bounds.endUtc;
      if (clippedEnd.isAfter(clippedStart)) {
        clockDuration -= _nightOverlapZoned(
          clippedStart,
          clippedEnd,
          jornada,
          location,
        );
      }
    } else {
      final clippedBreakStart = wallBreakStart.isAfter(bounds.wallStart)
          ? wallBreakStart
          : bounds.wallStart;
      final clippedBreakEnd = wallBreakEnd.isBefore(bounds.wallEnd)
          ? wallBreakEnd
          : bounds.wallEnd;
      if (clippedBreakEnd.isAfter(clippedBreakStart)) {
        clockDuration -= _nightOverlap(
          clippedBreakStart,
          clippedBreakEnd,
          jornada,
        );
      }
    }
  }

  if (clockDuration.isNegative) clockDuration = Duration.zero;
  final reducedSeconds =
      (clockDuration.inSeconds * 60 / jornada.nightHourMinutes).round();
  return NightHours(
    clock: clockDuration,
    reduced: Duration(seconds: reducedSeconds),
  );
}

Duration _nightOverlapZoned(
  DateTime startUtc,
  DateTime endUtc,
  Jornada jornada,
  tz.Location location,
) {
  final nightStartMinutes = jornada.nightStartMinutes;
  final nightEndMinutes = jornada.nightEndMinutes;
  if (nightStartMinutes < 0 ||
      nightStartMinutes >= 24 * 60 ||
      nightEndMinutes < 0 ||
      nightEndMinutes >= 24 * 60) {
    throw ArgumentError('Os horários noturnos devem estar dentro de um dia.');
  }
  if (nightStartMinutes == nightEndMinutes || !endUtc.isAfter(startUtc)) {
    return Duration.zero;
  }

  final startZoned = tz.TZDateTime.from(startUtc, location);
  final endZoned = tz.TZDateTime.from(endUtc, location);

  var total = Duration.zero;
  var day = DateTime(startZoned.year, startZoned.month, startZoned.day - 1);
  final lastDay = DateTime(endZoned.year, endZoned.month, endZoned.day);

  while (!day.isAfter(lastDay)) {
    final startH = nightStartMinutes ~/ 60;
    final startM = nightStartMinutes % 60;
    final endH = nightEndMinutes ~/ 60;
    final endM = nightEndMinutes % 60;
    final windowStart = tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day,
      startH,
      startM,
    ).toUtc();
    final endDayOffset = nightEndMinutes <= nightStartMinutes ? 1 : 0;
    final windowEnd = tz.TZDateTime(
      location,
      day.year,
      day.month,
      day.day + endDayOffset,
      endH,
      endM,
    ).toUtc();

    final overlapStart = startUtc.isAfter(windowStart) ? startUtc : windowStart;
    final overlapEnd = endUtc.isBefore(windowEnd) ? endUtc : windowEnd;
    if (overlapEnd.isAfter(overlapStart)) {
      total += overlapEnd.difference(overlapStart);
    }
    day = DateTime(day.year, day.month, day.day + 1);
  }

  return total;
}

Duration _nightOverlap(DateTime start, DateTime end, Jornada jornada) {
  final nightStartMinutes = jornada.nightStartMinutes;
  final nightEndMinutes = jornada.nightEndMinutes;
  if (nightStartMinutes < 0 ||
      nightStartMinutes >= 24 * 60 ||
      nightEndMinutes < 0 ||
      nightEndMinutes >= 24 * 60) {
    throw ArgumentError('Os horários noturnos devem estar dentro de um dia.');
  }
  if (nightStartMinutes == nightEndMinutes || !end.isAfter(start)) {
    return Duration.zero;
  }

  var total = Duration.zero;
  var day = DateTime(start.year, start.month, start.day)
      .subtract(const Duration(days: 1));
  final lastDay = DateTime(end.year, end.month, end.day);

  while (!day.isAfter(lastDay)) {
    final windowStart = day.add(Duration(minutes: nightStartMinutes));
    var windowEnd = day.add(Duration(minutes: nightEndMinutes));
    if (!windowEnd.isAfter(windowStart)) {
      windowEnd = windowEnd.add(const Duration(days: 1));
    }

    final overlapStart =
        start.isAfter(windowStart) ? start : windowStart;
    final overlapEnd = end.isBefore(windowEnd) ? end : windowEnd;
    if (overlapEnd.isAfter(overlapStart)) {
      total += overlapEnd.difference(overlapStart);
    }
    day = day.add(const Duration(days: 1));
  }

  return total;
}
