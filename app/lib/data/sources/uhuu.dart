// Uhuu: the city's events from the home page and the city search, then each event page
// (title, date, venue with coordinates, starting price, description and ticket rules).
import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import '../place.dart';

const _months = ['janeiro', 'fevereiro', 'marco', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro'];

String _between(String s, String a, String b) {
  final i = s.indexOf(a);
  if (i < 0) return '';
  final j = s.indexOf(b, i + a.length);
  return s.substring(i + a.length, j < 0 ? s.length : j);
}

String _plain(String h) => htmlToText(h).replaceAll(RegExp(r'\s+'), ' ').trim();

/// "19 de Março de 2027" + "às 21:00" → that moment in Brasília time.
DateTime? uhuuDate(String day, String? time) {
  final m = RegExp(r'(\d{1,2}) de ([a-z]+) de (\d{4})').firstMatch(fold(day));
  if (m == null) return null;
  final month = _months.indexOf(m[2]!) + 1;
  if (month == 0) return null;
  final t = RegExp(r'(\d{1,2})[:h](\d{2})').firstMatch(time ?? '');
  String two(Object n) => n.toString().padLeft(2, '0');
  return DateTime.parse('${m[3]}-${two(month)}-${two(m[1]!)}T${two(t?[1] ?? '20')}:${t?[2] ?? '00'}:00${place.tz}');
}

Event? parseUhuu(String html, String url) {
  final title = _plain(_between(html, '<h1 class="event-title">', '</h1>'));
  if (title.isEmpty) return null;
  final kind = _plain(_between(html, '<span class="event-category">', '</span>'));
  final box = _between(html, 'id="buy-box"', 'tabs-navigation-wrapper');
  final when = RegExp(r'<strong>([^<]+)</strong>\s*<br>\s*([^<]*)').firstMatch(_between(box, 'icon-clock', '</div>'));
  final start = when != null ? uhuuDate(when[1]!, when[2]) : null;
  if (start == null) return null;
  final place = _between(box, 'icon-pin', 'btn-outline');
  final geo = RegExp(r'maps/place/(-?\d+\.\d+),(-?\d+\.\d+)').firstMatch(box);
  final about = _between(html, 'tabs-content-item sobre', 'tabs-content-item beneficios');
  final rules = _between(html, 'tabs-content-item beneficios', 'tabs-content-item pontos-de-venda');
  String inner(String s) => htmlToText('<div $s').replaceFirst(RegExp(r'^[^>]*>'), '').trim();
  final cityLine = _plain(place.split('<br>').length > 1 ? place.split('<br>')[1] : '');
  return Event(
    id: 'uhuu-${RegExp(r'-(\d+)/?$').firstMatch(url)?[1] ?? url}',
    title: title,
    category: category(kind, title),
    start: start,
    image: RegExp(r'property="og:image" content="([^"]+)"').firstMatch(html)?[1],
    description: inner(about),
    rules: inner(rules),
    venue: Venue(
      name: RegExp(r'id="pageEventLocal">([^<]+)<').firstMatch(place)?[1]?.trim(),
      city: cityLine.split('/').first.isEmpty ? null : cityLine.split('/').first,
      lat: geo != null ? double.parse(geo[1]!) : null,
      lng: geo != null ? double.parse(geo[2]!) : null,
    ),
    priceFrom: brl(_plain(_between(box, 'icon-app-ticket', '</div>'))),
    soldOut: RegExp('esgotado', caseSensitive: false).hasMatch(box),
    sources: [Source('Uhuu', url)],
    detailed: true,
  )..rules = inner(rules);
}

class Uhuu implements EventSource {
  @override
  String get name => 'Uhuu';

  static List<String> get _pages => ['https://uhuu.com/', 'https://uhuu.com/busca?cidade=${place.slug}'];

  @override
  Stream<List<Event>> list(Net net) async* {
    final urls = <String>{};
    for (final p in _pages) {
      final html = await net.text(p).catchError((_) => null);
      for (final m in RegExp('https://uhuu\\.com/evento/${place.uf.toLowerCase()}/${place.slug}/[a-z0-9-]+').allMatches(html ?? '')) {
        urls.add(m[0]!);
      }
    }
    final batch = <Event>[];
    for (final u in urls) {
      final html = await net.text(u).catchError((_) => null);
      final e = html == null ? null : parseUhuu(html, u);
      if (e != null && !unwanted(null, e.title)) batch.add(e);
      if (batch.length == 4) {
        yield [...batch];
        batch.clear();
      }
    }
    if (batch.isNotEmpty) yield batch;
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
