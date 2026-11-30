class Jornada {
  const Jornada({
    this.scale = '5x2',
    this.dailyHours = 8,
    this.weeklyHours = 44,
    this.defaultBreakMinutes = 60,
    this.overtimePercent = 50,
    this.nightAdditionalPercent = 20,
    this.nightStartMinutes = 22 * 60,
    this.nightEndMinutes = 5 * 60,
    this.nightHourMinutes = 52.5,
  });

  final String scale;
  final double dailyHours;
  final double weeklyHours;
  final int defaultBreakMinutes;
  final double overtimePercent;
  final double nightAdditionalPercent;
  final int nightStartMinutes;
  final int nightEndMinutes;
  final double nightHourMinutes;

  Map<String, dynamic> toMap() => {
    'scale': scale,
    'dailyHours': dailyHours,
    'weeklyHours': weeklyHours,
    'defaultBreakMinutes': defaultBreakMinutes,
    'overtimePercent': overtimePercent,
    'nightAdditionalPercent': nightAdditionalPercent,
    'nightStartMinutes': nightStartMinutes,
    'nightEndMinutes': nightEndMinutes,
    'nightHourMinutes': nightHourMinutes,
  };

  factory Jornada.fromMap(Map<String, dynamic>? map) {
    if (map == null) return const Jornada();
    return Jornada(
      scale: map['scale'] as String? ?? '5x2',
      dailyHours: (map['dailyHours'] as num?)?.toDouble() ?? 8,
      weeklyHours: (map['weeklyHours'] as num?)?.toDouble() ?? 44,
      defaultBreakMinutes: (map['defaultBreakMinutes'] as num?)?.toInt() ?? 60,
      overtimePercent: (map['overtimePercent'] as num?)?.toDouble() ?? 50,
      nightAdditionalPercent:
          (map['nightAdditionalPercent'] as num?)?.toDouble() ?? 20,
      nightStartMinutes: (map['nightStartMinutes'] as num?)?.toInt() ?? 22 * 60,
      nightEndMinutes: (map['nightEndMinutes'] as num?)?.toInt() ?? 5 * 60,
      nightHourMinutes:
          (map['nightHourMinutes'] as num?)?.toDouble() ?? 52.5,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is Jornada &&
      other.scale == scale &&
      other.dailyHours == dailyHours &&
      other.weeklyHours == weeklyHours &&
      other.defaultBreakMinutes == defaultBreakMinutes &&
      other.overtimePercent == overtimePercent &&
      other.nightAdditionalPercent == nightAdditionalPercent &&
      other.nightStartMinutes == nightStartMinutes &&
      other.nightEndMinutes == nightEndMinutes &&
      other.nightHourMinutes == nightHourMinutes;

  @override
  int get hashCode => Object.hash(
    scale,
    dailyHours,
    weeklyHours,
    defaultBreakMinutes,
    overtimePercent,
    nightAdditionalPercent,
    nightStartMinutes,
    nightEndMinutes,
    nightHourMinutes,
  );
}
