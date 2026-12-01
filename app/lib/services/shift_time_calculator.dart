import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class ShiftTimeZoneOption {
  const ShiftTimeZoneOption({required this.id, required this.label});

  final String id;
  final String label;
}

const List<ShiftTimeZoneOption> supportedShiftTimeZones = [
  ShiftTimeZoneOption(
    id: 'America/Sao_Paulo',
    label: 'Brasília / São Paulo (America/Sao_Paulo)',
  ),
  ShiftTimeZoneOption(
    id: 'America/Manaus',
    label: 'Amazonas / Cuiabá (America/Manaus)',
  ),
  ShiftTimeZoneOption(
    id: 'America/Rio_Branco',
    label: 'Acre (America/Rio_Branco)',
  ),
  ShiftTimeZoneOption(
    id: 'America/Noronha',
    label: 'Fernando de Noronha (America/Noronha)',
  ),
  ShiftTimeZoneOption(
    id: 'America/New_York',
    label: 'Nova York — Horário de Verão (America/New_York)',
  ),
  ShiftTimeZoneOption(
    id: 'Europe/Lisbon',
    label: 'Lisboa — Horário de Verão (Europe/Lisbon)',
  ),
  ShiftTimeZoneOption(id: 'UTC', label: 'UTC (Tempo Universal)'),
];

bool _tzInitialized = false;

/// Garante que a base IANA do pacote `timezone` seja inicializada uma única vez.
void ensureTimeZonesInitialized() {
  if (_tzInitialized) return;
  tzdata.initializeTimeZones();
  _tzInitialized = true;
}

/// Resolve um [tz.Location] IANA compatível com o identificador informado ou com
/// o fuso horário atual do dispositivo.
tz.Location resolveLocalTimeZoneLocation({
  String? preferredTimeZoneId,
  DateTime? reference,
}) {
  ensureTimeZonesInitialized();
  if (preferredTimeZoneId != null && preferredTimeZoneId.trim().isNotEmpty) {
    try {
      return tz.getLocation(preferredTimeZoneId.trim());
    } catch (_) {
      // Continua para detecção automática se o identificador for desconhecido.
    }
  }

  final now = reference ?? DateTime.now();
  final targetOffset = now.timeZoneOffset;
  const preferredCandidates = <String>[
    'America/Sao_Paulo',
    'America/Manaus',
    'America/Cuiaba',
    'America/Rio_Branco',
    'America/Noronha',
    'America/Bahia',
    'America/Fortaleza',
    'America/Recife',
    'America/Belem',
    'UTC',
  ];

  final utcMs = now.toUtc().millisecondsSinceEpoch;
  for (final name in preferredCandidates) {
    try {
      final candidate = tz.getLocation(name);
      if (candidate.timeZone(utcMs).offset == targetOffset) {
        return candidate;
      }
    } catch (_) {
      // Ignora caso não exista na base carregada.
    }
  }

  for (final location in tz.timeZoneDatabase.locations.values) {
    if (location.timeZone(utcMs).offset == targetOffset) {
      return location;
    }
  }

  return tz.UTC;
}

class ResolvedShiftBounds {
  const ResolvedShiftBounds({
    required this.startUtc,
    required this.endUtc,
    required this.wallStart,
    required this.wallEnd,
  });

  final DateTime startUtc;
  final DateTime endUtc;
  final DateTime wallStart;
  final DateTime wallEnd;

  Duration get duration {
    final diff = endUtc.difference(startUtc);
    return diff.isNegative ? Duration.zero : diff;
  }
}

/// Converte um horário de parede ([wallTime]) para um instante UTC exato
/// considerando fuso horário IANA e transições de horário de verão (DST).
DateTime wallTimeToUtc(DateTime wallTime, {String? timeZoneId}) {
  if (wallTime.isUtc) return wallTime;
  if (timeZoneId == null || timeZoneId.trim().isEmpty) {
    return wallTime.toUtc();
  }
  final location = resolveLocalTimeZoneLocation(
    preferredTimeZoneId: timeZoneId,
    reference: wallTime,
  );
  return tz.TZDateTime(
    location,
    wallTime.year,
    wallTime.month,
    wallTime.day,
    wallTime.hour,
    wallTime.minute,
    wallTime.second,
    wallTime.millisecond,
    wallTime.microsecond,
  ).toUtc();
}

DateTime _addCalendarDay(DateTime value, [int days = 1]) => DateTime(
  value.year,
  value.month,
  value.day + days,
  value.hour,
  value.minute,
  value.second,
  value.millisecond,
  value.microsecond,
);

/// Resolve início e término reais (em UTC) de um plantão que pode atravessar a
/// meia-noite, vários dias consecutivos, fusos horários diferentes e mudanças
/// de horário de verão (DST).
ResolvedShiftBounds resolveShiftBounds({
  required DateTime start,
  required DateTime end,
  String? timeZoneId,
}) {
  var wallEnd = end;
  var startUtc = wallTimeToUtc(start, timeZoneId: timeZoneId);
  var endUtc = wallTimeToUtc(wallEnd, timeZoneId: timeZoneId);

  if (!endUtc.isAfter(startUtc)) {
    wallEnd = _addCalendarDay(wallEnd, 1);
    endUtc = wallTimeToUtc(wallEnd, timeZoneId: timeZoneId);
  }

  return ResolvedShiftBounds(
    startUtc: startUtc,
    endUtc: endUtc,
    wallStart: start,
    wallEnd: wallEnd,
  );
}

/// Calcula a duração real bruta de um plantão considerando fuso e DST.
Duration resolveShiftDuration({
  required DateTime start,
  required DateTime end,
  String? timeZoneId,
}) {
  return resolveShiftBounds(
    start: start,
    end: end,
    timeZoneId: timeZoneId,
  ).duration;
}

/// Calcula a duração real do intervalo intrajornada considerando virada de dia,
/// múltiplos dias, fuso horário e horário de verão (DST).
Duration resolveBreakDuration({
  required DateTime shiftStart,
  required DateTime shiftEnd,
  DateTime? intervalStart,
  DateTime? intervalEnd,
  String? timeZoneId,
}) {
  if (intervalStart == null || intervalEnd == null) return Duration.zero;
  final shiftBounds = resolveShiftBounds(
    start: shiftStart,
    end: shiftEnd,
    timeZoneId: timeZoneId,
  );

  var wallBreakStart = intervalStart;
  var breakStartUtc = wallTimeToUtc(wallBreakStart, timeZoneId: timeZoneId);
  while (breakStartUtc.isBefore(shiftBounds.startUtc) &&
      wallBreakStart.difference(shiftStart).inDays.abs() <= 4) {
    final candidate = _addCalendarDay(wallBreakStart, 1);
    final candidateUtc = wallTimeToUtc(candidate, timeZoneId: timeZoneId);
    if (!candidateUtc.isAfter(shiftBounds.endUtc)) {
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
    wallBreakEnd = _addCalendarDay(wallBreakEnd, 1);
    breakEndUtc = wallTimeToUtc(wallBreakEnd, timeZoneId: timeZoneId);
  }

  final clippedStart = breakStartUtc.isAfter(shiftBounds.startUtc)
      ? breakStartUtc
      : shiftBounds.startUtc;
  final clippedEnd = breakEndUtc.isBefore(shiftBounds.endUtc)
      ? breakEndUtc
      : shiftBounds.endUtc;
  if (!clippedEnd.isAfter(clippedStart)) {
    final fallback = breakEndUtc.difference(breakStartUtc);
    return fallback.isNegative ? Duration.zero : fallback;
  }
  return clippedEnd.difference(clippedStart);
}

/// Retorna a lista de opções de fuso garantindo que [currentId] apareça no menu.
List<ShiftTimeZoneOption> timeZoneOptionsIncluding(String currentId) {
  if (supportedShiftTimeZones.any((option) => option.id == currentId)) {
    return supportedShiftTimeZones;
  }
  return [
    ShiftTimeZoneOption(id: currentId, label: '$currentId (Dispositivo)'),
    ...supportedShiftTimeZones,
  ];
}
