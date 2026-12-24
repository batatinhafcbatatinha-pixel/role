import 'package:intl/intl.dart';

import 'data/event.dart';
import 'data/place.dart';
import 'titles.dart';

final _day = DateFormat("EEE, d 'de' MMM", 'pt_BR');
final _longDay = DateFormat("EEEE, d 'de' MMMM", 'pt_BR');
final _longDayYear = DateFormat("EEEE, d 'de' MMMM 'de' y", 'pt_BR');
final _money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
final _moneyRound = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 0);

/// Shown in the city's time whatever the phone's zone.
DateTime local(DateTime d) => d.toUtc().add(Duration(hours: place.offset));

String hour(DateTime d) {
  final l = local(d);
  return l.minute == 0 ? '${l.hour}h' : '${l.hour}h${l.minute.toString().padLeft(2, '0')}';
}

/// "às 21h", "à 1h30".
String atHour(DateTime d) => '${local(d).hour == 1 ? 'à' : 'às'} ${hour(d)}';

/// "Sáb, 20 de mar às 21h", or "Hoje às 21h" / "Amanhã às 21h"; without the hour when the site gave none.
String when(DateTime d, {bool time = true}) {
  final l = local(d);
  final today = local(DateTime.now());
  final days = DateTime(l.year, l.month, l.day).difference(DateTime(today.year, today.month, today.day)).inDays;
  final day = switch (days) { 0 => 'hoje', 1 => 'amanhã', _ => _day.format(l).replaceAll('.', '') };
  final cap = '${day[0].toUpperCase()}${day.substring(1)}';
  return time ? '$cap ${atHour(d)}' : cap;
}

/// It began on an earlier day and still goes on.
bool running(Event e) {
  final start = local(e.start);
  final today = local(DateTime.now());
  final began = DateTime(start.year, start.month, start.day).isBefore(DateTime(today.year, today.month, today.day));
  return began && e.end != null && !e.isOver;
}

/// The card's date: its start, or "Até sex, 18 de dez" for something that began on an earlier day
/// and still runs (a season, an exhibition, a course), whose first day says nothing now.
String eventWhen(Event e) {
  if (running(e)) return 'Até ${when(e.endsAt, time: false).toLowerCase()}';
  return when(e.start, time: e.timeKnown);
}

String longWhen(DateTime d, {bool time = true}) {
  // the year only when it is not this one
  final s = (local(d).year == local(DateTime.now()).year ? _longDay : _longDayYear).format(local(d));
  final day = '${s[0].toUpperCase()}${s.substring(1)}';
  return time ? '$day ${atHour(d)}' : day;
}

String money(double v) => v == v.roundToDouble() ? _moneyRound.format(v) : _money.format(v);

/// The card's price line.
String priceLine(Event e) {
  if (e.soldOut) return 'Esgotado';
  if (e.isFree || e.priceFrom == 0) return 'Grátis';
  if (e.priceFrom == null) return 'Preço no site';
  return '${e.freeToo ? 'Grátis ou a' : 'A'} partir de ${money(e.priceFrom!)}';
}

String distance(double km) => km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(km < 10 ? 1 : 0).replaceAll('.', ',')} km';

const monthNames = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];
