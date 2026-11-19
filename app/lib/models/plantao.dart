class Plantao {
  Plantao({
    required this.id,
    required this.date,
    required this.start,
    required this.end,
    required this.regularHours,
  });

  final String id;
  final DateTime date;
  final DateTime start;
  final DateTime end;
  final double regularHours;

  Duration get duration {
    var finish = end;
    if (!finish.isAfter(start)) {
      finish = finish.add(const Duration(days: 1));
    }
    return finish.difference(start);
  }

  double get durationHours => duration.inMinutes / 60;
  double get extraHours =>
      (durationHours - regularHours).clamp(0, double.infinity).toDouble();

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date.toIso8601String(),
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'regularHours': regularHours,
      };

  factory Plantao.fromMap(Map<String, dynamic> map) => Plantao(
        id: map['id'] as String,
        date: DateTime.parse(map['date'] as String),
        start: DateTime.parse(map['start'] as String),
        end: DateTime.parse(map['end'] as String),
        regularHours: (map['regularHours'] as num).toDouble(),
      );
}
