import '../models/jornada.dart';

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

  final shiftEnd = end.isAfter(start) ? end : end.add(const Duration(days: 1));
  var clockDuration = _nightOverlap(start, shiftEnd, jornada);

  if (intervalStart != null && intervalEnd != null) {
    var breakEnd = intervalEnd;
    if (!breakEnd.isAfter(intervalStart)) {
      breakEnd = breakEnd.add(const Duration(days: 1));
    }
    final clippedBreakStart =
        intervalStart.isAfter(start) ? intervalStart : start;
    final clippedBreakEnd = breakEnd.isBefore(shiftEnd) ? breakEnd : shiftEnd;
    if (clippedBreakEnd.isAfter(clippedBreakStart)) {
      clockDuration -=
          _nightOverlap(clippedBreakStart, clippedBreakEnd, jornada);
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
