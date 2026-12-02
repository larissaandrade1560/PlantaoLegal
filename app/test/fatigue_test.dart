import 'package:flutter_test/flutter_test.dart';
import 'package:plantaolegal/models/plantao.dart';
import 'package:plantaolegal/services/battery_service.dart';

Plantao _shift(String id, DateTime start, DateTime end) => Plantao(
  id: id,
  date: DateTime(start.year, start.month, start.day),
  start: start,
  end: end,
  regularHours: 12,
  employeeId: 'e1',
  timeZoneId: 'America/Sao_Paulo',
);

void main() {
  test(
    'plantão noturno descarrega mais a bateria que diurno de mesma duração',
    () {
      final day = [
        _shift('d', DateTime(2026, 12, 2, 7), DateTime(2026, 12, 2, 19)),
      ];
      final night = [
        _shift('n', DateTime(2026, 12, 2, 19), DateTime(2026, 12, 3, 7)),
      ];
      final ref = DateTime(2026, 12, 2);

      final dayBattery = calculateHumanBatterySnapshot(
        12,
        fatigue: calculateWeeklyFatigue(records: day, referenceDate: ref),
      );
      final nightFatigue = calculateWeeklyFatigue(
        records: night,
        referenceDate: ref,
      );
      final nightBattery = calculateHumanBatterySnapshot(
        12,
        fatigue: nightFatigue,
      );

      expect(dayBattery.percent, 84);
      expect(nightFatigue.nightHours, 7);
      expect(nightFatigue.nightPenalty, 3.5);
      expect(nightBattery.percent, lessThan(dayBattery.percent));
    },
  );

  test('descanso menor que 11h entre jornadas soma desgaste', () {
    final records = [
      _shift('a', DateTime(2026, 11, 30, 7), DateTime(2026, 11, 30, 19)),
      _shift('b', DateTime(2026, 12, 1, 1), DateTime(2026, 12, 1, 5)),
    ];
    final fatigue = calculateWeeklyFatigue(
      records: records,
      referenceDate: DateTime(2026, 12, 1),
    );
    expect(fatigue.shortRestCount, 1);
    expect(fatigue.shortRestPenalty, 5); // 6h de descanso: faltaram 5h
  });

  test('a partir do 6º dia seguido a bateria recebe penalidade', () {
    final records = [
      for (var d = 0; d < 7; d++)
        _shift(
          's$d',
          DateTime(2026, 11, 30 + d, 8),
          DateTime(2026, 11, 30 + d, 14),
        ),
    ];
    final fatigue = calculateWeeklyFatigue(
      records: records,
      referenceDate: DateTime(2026, 12, 2),
    );
    expect(fatigue.maxConsecutiveDays, 7);
    expect(fatigue.consecutivePenalty, 8); // 6º e 7º dias: +4h cada
  });

  test('desgaste extra pode levar ao risco de fadiga mesmo abaixo de 60h', () {
    final battery = calculateHumanBatterySnapshot(
      56,
      fatigue: const FatigueBreakdown(nightPenalty: 6),
    );
    expect(battery.weeklyHours, 56);
    expect(battery.fatigueLoadHours, 62);
    expect(battery.isOverloaded, isTrue);
    expect(battery.exceededHours, 0);
  });
}
