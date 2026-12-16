import 'package:intl/intl.dart';

import 'data/event.dart';
import 'data/place.dart';

final _day = DateFormat("EEE, d 'de' MMM", 'pt_BR');
final _longDay = DateFormat("EEEE, d 'de' MMMM 'de' y", 'pt_BR');
final _money = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 2);
final _moneyRound = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$', decimalDigits: 0);

/// Shown in the city's time whatever the phone's zone.
DateTime local(DateTime d) => d.toUtc().add(Duration(hours: place.offset));

String hour(DateTime d) {
  final l = local(d);
  return l.minute == 0 ? '${l.hour}h' : '${l.hour}h${l.minute.toString().padLeft(2, '0')}';
}

/// "sáb, 20 de mar · 21h", or "hoje · 21h" / "amanhã · 21h"; without the hour when the site gave none.
String when(DateTime d, {bool time = true}) {
  final l = local(d);
  final today = local(DateTime.now());
  final days = DateTime(l.year, l.month, l.day).difference(DateTime(today.year, today.month, today.day)).inDays;
  final day = switch (days) { 0 => 'hoje', 1 => 'amanhã', _ => _day.format(l).replaceAll('.', '') };
  final cap = '${day[0].toUpperCase()}${day.substring(1)}';
  return time ? '$cap · ${hour(d)}' : cap;
}

/// The card's date: its start, or "Até sex, 18 de dez" for something that began on an earlier day
/// and still runs (a season, an exhibition, a course), whose first day says nothing now.
String eventWhen(Event e) {
  final start = local(e.start);
  final today = local(DateTime.now());
  final began = DateTime(start.year, start.month, start.day).isBefore(DateTime(today.year, today.month, today.day));
  if (began && e.end != null && !e.isOver) return 'Até ${when(e.endsAt, time: false).toLowerCase()}';
  return when(e.start, time: e.timeKnown);
}

String longWhen(DateTime d, {bool time = true}) {
  final s = _longDay.format(local(d));
  final day = '${s[0].toUpperCase()}${s.substring(1)}';
  return time ? '$day · ${hour(d)}' : '$day · horário no site';
}

String money(double v) => v == v.roundToDouble() ? _moneyRound.format(v) : _money.format(v);

/// The card's price line.
String priceLine(Event e) {
  if (e.isFree || e.priceFrom == 0) return 'Grátis';
  if (e.priceFrom == null) return 'Preço no site';
  return 'a partir de ${money(e.priceFrom!)}';
}

String distance(double km) => km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(km < 10 ? 1 : 0).replaceAll('.', ',')} km';

const monthNames = ['janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

/// Price in the card: "R$ 130", "GRÁTIS", or null when the site keeps it.
String? shortPrice(Event e) {
  if (e.isFree || e.priceFrom == 0) return 'GRÁTIS';
  if (e.priceFrom == null) return null;
  return money(e.priceFrom!);
}
