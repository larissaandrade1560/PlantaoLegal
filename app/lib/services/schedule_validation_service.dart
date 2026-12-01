import 'package:intl/intl.dart';

import '../models/plantao.dart';
import '../models/work_contract.dart';
import 'battery_service.dart';

enum ScheduleRiskSeverity { illegal, unsafe, warning }

class ShiftConflict {
  const ShiftConflict({
    required this.existingShift,
    required this.overlapStart,
    required this.overlapEnd,
  });

  final Plantao existingShift;
  final DateTime overlapStart;
  final DateTime overlapEnd;

  Duration get overlapDuration => overlapEnd.difference(overlapStart);

  String get message {
    final location =
        (existingShift.contractName != null &&
            existingShift.contractName!.trim().isNotEmpty)
        ? existingShift.contractName!.trim()
        : existingShift.activity;
    final dateLabel = DateFormat('dd/MM/yyyy').format(existingShift.date);
    final exStart = DateFormat('HH:mm').format(shiftRealStart(existingShift));
    final exEnd = DateFormat('HH:mm').format(shiftRealEnd(existingShift));
    final ovStart = DateFormat('HH:mm').format(overlapStart);
    final ovEnd = DateFormat('HH:mm').format(overlapEnd);
    return 'Não é possível salvar: este horário sobrepõe o plantão já '
        'cadastrado em $location ($dateLabel, $exStart → $exEnd). '
        'Conflito entre $ovStart e $ovEnd.';
  }
}

class ScheduleRiskAlert {
  const ScheduleRiskAlert({
    required this.code,
    required this.severity,
    required this.title,
    required this.description,
    this.shiftId,
  });

  final String code;
  final ScheduleRiskSeverity severity;
  final String title;
  final String description;
  final String? shiftId;

  String get badgeLabel {
    switch (severity) {
      case ScheduleRiskSeverity.illegal:
        return 'POTENCIALMENTE ILEGAL';
      case ScheduleRiskSeverity.unsafe:
        return 'JORNADA INSEGURA';
      case ScheduleRiskSeverity.warning:
        return 'ATENÇÃO';
    }
  }
}

DateTime shiftRealStart(Plantao shift) => shift.realStartUtc.toLocal();

DateTime shiftRealEnd(Plantao shift) => shift.realEndUtc.toLocal();

String _formatDurationHoursMinutes(Duration duration) {
  final minutes = duration.inMinutes;
  if (minutes <= 0) return '0h';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  if (m == 0) return '${h}h';
  if (h == 0) return '${m}min';
  return '${h}h ${m}min';
}

/// Detecta automaticamente sobreposições de horário entre [candidate] e os
/// demais plantões do mesmo trabalhador (em qualquer contrato/hospital).
List<ShiftConflict> detectShiftConflicts({
  required Plantao candidate,
  required List<Plantao> existingRecords,
}) {
  final candStartUtc = candidate.realStartUtc;
  final candEndUtc = candidate.realEndUtc;
  final conflicts = <ShiftConflict>[];

  for (final existing in existingRecords) {
    if (existing.id == candidate.id || existing.deletedAt != null) continue;
    if (candidate.employeeId != null &&
        existing.employeeId != null &&
        existing.employeeId != candidate.employeeId) {
      continue;
    }

    final exStartUtc = existing.realStartUtc;
    final exEndUtc = existing.realEndUtc;

    // Interseção estrita em UTC: garante precisão mesmo entre fusos horários
    // diferentes, mudanças de horário de verão (DST) e plantões multi-dia.
    if (candStartUtc.isBefore(exEndUtc) && exStartUtc.isBefore(candEndUtc)) {
      final overlapStart =
          (candStartUtc.isAfter(exStartUtc) ? candStartUtc : exStartUtc)
              .toLocal();
      final overlapEnd =
          (candEndUtc.isBefore(exEndUtc) ? candEndUtc : exEndUtc).toLocal();
      conflicts.add(
        ShiftConflict(
          existingShift: existing,
          overlapStart: overlapStart,
          overlapEnd: overlapEnd,
        ),
      );
    }
  }

  conflicts.sort((a, b) => a.overlapStart.compareTo(b.overlapStart));
  return conflicts;
}

/// Avalia se um plantão (ou a escala semanal consolidada de um trabalhador)
/// apresenta jornadas potencialmente ilegais ou inseguras (NR-17 / OMS / CLT).
List<ScheduleRiskAlert> evaluateScheduleRisks({
  required String employeeId,
  required List<Plantao> records,
  List<WorkContract> contracts = const [],
  Plantao? candidate,
  DateTime? referenceDate,
}) {
  final employeeRecords = records
      .where(
        (item) =>
            item.deletedAt == null &&
            item.employeeId == employeeId &&
            (candidate == null || item.id != candidate.id),
      )
      .toList();

  final allShifts = <Plantao>[
    ...employeeRecords,
    ?candidate,
  ]..sort((a, b) => a.realStartUtc.compareTo(b.realStartUtc));

  if (allShifts.isEmpty) return const [];

  final refDate = candidate?.date ?? referenceDate ?? DateTime.now();
  final weekStart = weekStartForDate(refDate);
  final weekEnd = weekStart.add(const Duration(days: 7));
  final alerts = <ScheduleRiskAlert>[];

  // 1. Conflitos existentes quando estamos auditando a escala já gravada.
  if (candidate == null) {
    final seenPairs = <String>{};
    for (final shift in allShifts) {
      final day = DateTime(shift.date.year, shift.date.month, shift.date.day);
      if (day.isBefore(weekStart) || !day.isBefore(weekEnd)) continue;
      final conflicts = detectShiftConflicts(
        candidate: shift,
        existingRecords: allShifts,
      );
      for (final conflict in conflicts) {
        final pairKey = [shift.id, conflict.existingShift.id]..sort();
        if (seenPairs.add(pairKey.join('|'))) {
          alerts.add(
            ScheduleRiskAlert(
              code: 'schedule_conflict',
              severity: ScheduleRiskSeverity.illegal,
              title: 'Conflito de escala detectado',
              description: conflict.message,
              shiftId: shift.id,
            ),
          );
        }
      }
    }
  }

  // 2. Carga semanal consolidada > 60h (NR-17 / OMS).
  final weekShifts = allShifts.where((shift) {
    final day = DateTime(shift.date.year, shift.date.month, shift.date.day);
    return !day.isBefore(weekStart) && day.isBefore(weekEnd);
  }).toList();
  final weeklyHours = weekShifts.fold(
    0.0,
    (total, shift) => total + shift.effectiveHours,
  );
  if (weeklyHours > weeklySafeLimitHours) {
    alerts.add(
      ScheduleRiskAlert(
        code: 'weekly_over_60h',
        severity: ScheduleRiskSeverity.unsafe,
        title: 'Carga semanal acima do limite seguro (60h)',
        description:
            'A soma de todos os contratos nesta semana chega a '
            '${formatCompactHours(weeklyHours)} (limite NR-17 / OMS: 60h). '
            'Alto risco de fadiga e burnout.',
        shiftId: candidate?.id,
      ),
    );
  }

  // 3. Descanso interjornada < 11h entre plantões consecutivos (Art. 66 CLT).
  final reportedRestPairs = <String>{};
  for (var i = 0; i < allShifts.length - 1; i++) {
    final prev = allShifts[i];
    final next = allShifts[i + 1];
    if (candidate != null &&
        prev.id != candidate.id &&
        next.id != candidate.id) {
      continue;
    }
    if (candidate == null) {
      final prevDay = DateTime(prev.date.year, prev.date.month, prev.date.day);
      final nextDay = DateTime(next.date.year, next.date.month, next.date.day);
      final inWeek =
          (!prevDay.isBefore(weekStart) && prevDay.isBefore(weekEnd)) ||
          (!nextDay.isBefore(weekStart) && nextDay.isBefore(weekEnd));
      if (!inWeek) continue;
    }

    final gap = next.realStartUtc.difference(prev.realEndUtc);
    if (!gap.isNegative && gap < const Duration(hours: 11)) {
      final key = '${prev.id}->${next.id}';
      if (reportedRestPairs.add(key)) {
        final prevLoc = prev.contractName ?? prev.activity;
        final nextLoc = next.contractName ?? next.activity;
        alerts.add(
          ScheduleRiskAlert(
            code: 'intershift_rest_under_11h',
            severity: ScheduleRiskSeverity.illegal,
            title: 'Descanso entre plantões menor que 11h',
            description:
                'Intervalo de apenas ${_formatDurationHoursMinutes(gap)} entre '
                '$prevLoc (${DateFormat('dd/MM HH:mm').format(shiftRealEnd(prev))}) e '
                '$nextLoc (${DateFormat('dd/MM HH:mm').format(shiftRealStart(next))}). '
                'Abaixo do mínimo de 11h (Art. 66 CLT / segurança ocupacional).',
            shiftId: candidate?.id ?? next.id,
          ),
        );
      }
    }
  }

  // 4 e 5. Regras por plantão: sem intervalo (> 6h) e duração contínua > 12h.
  final shiftsToInspect = candidate != null ? [candidate] : weekShifts;
  var addedNoBreak = false;
  var addedOver12h = false;
  for (final shift in shiftsToInspect) {
    if (!addedNoBreak &&
        shift.duration.inMinutes > 6 * 60 &&
        shift.intervalDuration == Duration.zero) {
      addedNoBreak = true;
      alerts.add(
        ScheduleRiskAlert(
          code: 'missing_break_over_6h',
          severity: ScheduleRiskSeverity.illegal,
          title: 'Plantão acima de 6h sem intervalo registrado',
          description:
              'Jornada de ${formatCompactHours(shift.durationHours)} em '
              '${DateFormat('dd/MM').format(shift.date)} sem pausa intrajornada '
              '(Art. 71 CLT recomenda intervalo mínimo de 1h em jornadas > 6h).',
          shiftId: shift.id,
        ),
      );
    }
    if (!addedOver12h && shift.effectiveDuration.inMinutes > 12 * 60) {
      addedOver12h = true;
      alerts.add(
        ScheduleRiskAlert(
          code: 'continuous_over_12h',
          severity: ScheduleRiskSeverity.unsafe,
          title: 'Plantão contínuo acima de 12h efetivas',
          description:
              'Plantão de ${formatCompactHours(shift.effectiveHours)} em '
              '${DateFormat('dd/MM').format(shift.date)} eleva o risco de fadiga '
              'aguda e erro operacional.',
          shiftId: shift.id,
        ),
      );
    }
  }

  // 6. Mais de 6 dias consecutivos trabalhados sem folga semanal (DSR).
  final distinctDays =
      allShifts
          .map(
            (shift) => DateTime(shift.date.year, shift.date.month, shift.date.day),
          )
          .toSet()
          .toList()
        ..sort();
  if (distinctDays.length >= 7) {
    final targetDay = DateTime(refDate.year, refDate.month, refDate.day);
    var streak = 1;
    var bestStreak = 1;
    var streakCoversTarget = distinctDays.first == targetDay;
    var maxRelevantStreak = 0;

    for (var i = 1; i < distinctDays.length; i++) {
      final diffDays = distinctDays[i].difference(distinctDays[i - 1]).inDays;
      if (diffDays == 1) {
        streak++;
        if (distinctDays[i] == targetDay) streakCoversTarget = true;
      } else {
        if (streakCoversTarget && streak > maxRelevantStreak) {
          maxRelevantStreak = streak;
        }
        if (streak > bestStreak) bestStreak = streak;
        streak = 1;
        streakCoversTarget = distinctDays[i] == targetDay;
      }
    }
    if (streakCoversTarget && streak > maxRelevantStreak) {
      maxRelevantStreak = streak;
    }
    if (streak > bestStreak) bestStreak = streak;

    final reportedStreak = candidate != null ? maxRelevantStreak : bestStreak;
    if (reportedStreak >= 7) {
      alerts.add(
        ScheduleRiskAlert(
          code: 'consecutive_days_over_6',
          severity: ScheduleRiskSeverity.illegal,
          title: '$reportedStreak dias consecutivos sem folga',
          description:
              'Sequência de $reportedStreak dias seguidos com plantões sem '
              'descanso semanal de 24h (Art. 67 CLT / alto risco de exaustão).',
          shiftId: candidate?.id,
        ),
      );
    }
  }

  // 7. Limite semanal do contrato específico excedido.
  final employeeContracts = contracts
      .where((c) => c.employeeId == employeeId && c.active)
      .toList();
  final contractsToCheck = candidate?.contractId != null
      ? employeeContracts.where((c) => c.id == candidate!.contractId).toList()
      : employeeContracts;
  for (final contract in contractsToCheck) {
    final contractHours = weekShifts
        .where((shift) => shift.contractId == contract.id)
        .fold(0.0, (total, shift) => total + shift.effectiveHours);
    if (contractHours > contract.weeklyLimitHours) {
      alerts.add(
        ScheduleRiskAlert(
          code: 'contract_limit_exceeded_${contract.id}',
          severity: ScheduleRiskSeverity.warning,
          title: 'Limite semanal excedido em ${contract.institution}',
          description:
              'Foram acumuladas ${formatCompactHours(contractHours)} nesta semana '
              'para o contrato ${contract.institution} '
              '(limite configurado: ${formatCompactHours(contract.weeklyLimitHours)}).',
          shiftId: candidate?.id,
        ),
      );
    }
  }

  return alerts;
}

/// Retorna rótulos curtos de alerta associados a um plantão específico para
/// exibição nos cards das telas Resumo e Mensal.
List<String> shiftRiskBadges({
  required Plantao shift,
  required List<Plantao> allEmployeeRecords,
}) {
  final badges = <String>[];
  if (detectShiftConflicts(
    candidate: shift,
    existingRecords: allEmployeeRecords,
  ).isNotEmpty) {
    badges.add('CONFLITO');
  }
  if (shift.duration.inMinutes > 6 * 60 &&
      shift.intervalDuration == Duration.zero) {
    badges.add('SEM INTERVALO');
  }
  if (shift.effectiveDuration.inMinutes > 12 * 60) {
    badges.add('> 12H CONTÍNUAS');
  }

  final sorted = allEmployeeRecords
      .where(
        (item) =>
            item.deletedAt == null &&
            (shift.employeeId == null || item.employeeId == shift.employeeId),
      )
      .toList()
    ..sort((a, b) => a.realStartUtc.compareTo(b.realStartUtc));
  final index = sorted.indexWhere((item) => item.id == shift.id);
  if (index > 0) {
    final gap = shift.realStartUtc.difference(sorted[index - 1].realEndUtc);
    if (!gap.isNegative && gap < const Duration(hours: 11)) {
      badges.add('DESCANSO < 11H');
    }
  }
  return badges;
}
