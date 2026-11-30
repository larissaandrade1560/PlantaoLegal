/// Utilitários de data seguros contra horário de verão.
///
/// Regra geral do projeto: aritmética de *calendário* (dia seguinte, início
/// da semana) é feita com o construtor `DateTime(ano, mes, dia + n)`, que
/// respeita mudanças de horário; aritmética de *duração* é feita sobre
/// instantes UTC (`fim.difference(inicio)`). Nunca somamos `Duration(days: 1)`
/// a um horário local, pois num dia de 23h ou 25h isso desloca o relógio.
library;

/// Meia-noite local do dia de [d].
DateTime inicioDoDia(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day);
}

/// Segunda-feira 00:00 (local) da semana que contém [d].
DateTime inicioDaSemana(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month, l.day - (l.weekday - DateTime.monday));
}

/// Segunda-feira 00:00 (local) da semana seguinte a [d].
DateTime fimDaSemana(DateTime d) {
  final s = inicioDaSemana(d);
  return DateTime(s.year, s.month, s.day + 7);
}

DateTime inicioDoMes(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month);
}

DateTime fimDoMes(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month + 1);
}

int diasNoMes(DateTime d) {
  final l = d.toLocal();
  return DateTime(l.year, l.month + 1, 0).day;
}

/// Combina uma data de calendário com hora/minuto locais.
DateTime combinar(DateTime dia, int hora, int minuto) =>
    DateTime(dia.year, dia.month, dia.day, hora, minuto);

/// Calcula o fim de um plantão a partir do início e do horário de término.
///
/// Se o horário de término for menor ou igual ao de início, o plantão
/// atravessa a meia-noite e termina no dia seguinte (ex.: 19h → 7h).
/// [diasExtras] permite plantões que atravessam vários dias.
DateTime calcularFim({
  required DateTime inicioLocal,
  required int horaFim,
  required int minutoFim,
  int diasExtras = 0,
}) {
  var fim = DateTime(
    inicioLocal.year,
    inicioLocal.month,
    inicioLocal.day + diasExtras,
    horaFim,
    minutoFim,
  );
  if (!fim.isAfter(inicioLocal)) {
    fim = DateTime(
      inicioLocal.year,
      inicioLocal.month,
      inicioLocal.day + diasExtras + 1,
      horaFim,
      minutoFim,
    );
  }
  return fim;
}

bool mesmoDia(DateTime a, DateTime b) {
  final x = a.toLocal();
  final y = b.toLocal();
  return x.year == y.year && x.month == y.month && x.day == y.day;
}

/// Formata horas decimais como "12h" ou "2h 48min".
String formatarHoras(double horas) {
  final totalMin = (horas * 60).round();
  final h = totalMin ~/ 60;
  final m = totalMin % 60;
  if (m == 0) return '${h}h';
  return '${h}h ${m.toString().padLeft(2, '0')}min';
}

/// Formata horas de forma compacta ("12h", "7,5h").
String formatarHorasCurto(double horas) {
  if ((horas - horas.round()).abs() < 0.01) return '${horas.round()}h';
  return '${horas.toStringAsFixed(1).replaceAll('.', ',')}h';
}
