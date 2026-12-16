// Clube do Ingresso: national site. The region is picked by a session cookie (POST filtrarEstados = RS),
// then the home lists the state's events; each event page tells the city, the start time and every
// ticket lot with its price (schema.org Products). Only the city's are kept.
import 'dart:convert';

import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import 'uhuu.dart' show uhuuDate;
import '../place.dart';

const _base = 'https://www.clubedoingresso.com';

String _plain(String s) => htmlToText(s).replaceAll(RegExp(r'\s+'), ' ').trim();

String? _class(String html, String cls) {
  final m = RegExp('class="$cls"[^>]*>(.*?)</div>', dotAll: true).firstMatch(html);
  return m == null ? null : _plain(m[1]!);
}

/// One event page → event, or null when it is not in the city (or not an event).
Event? parseClube(String html, String url) {
  final title = RegExp(r'data-nome="([^"]+)"').firstMatch(html)?[1];
  if (title == null) return null;
  final local = RegExp(r'class="PageEvent__local">(.*?</div>\s*<div class="PageEvent__desc">.*?</div>)', dotAll: true).firstMatch(html)?[1] ?? '';
  final venueName = _class(local, 'PageEvent__subTitle');
  final address = _class(local, 'PageEvent__desc') ?? '';
  if (!fold(address).contains(fold(place.name))) return null;
  final when = RegExp(r'class="PageEvent__select">\s*<div class="PageEvent__desc">([^<]+)<').firstMatch(html)?[1] ?? '';
  final start = uhuuDate(when, RegExp(r'In[ií]cio:?\s*(\d{1,2}[:h]\d{2})').firstMatch(when)?[1] ?? RegExp(r'\d{1,2}:\d{2}').firstMatch(when)?[0]);
  if (start == null) return null;

  final tickets = <Ticket>[];
  var soldOut = true;
  for (final m in RegExp(r'application/ld\+json[^>]*>(.*?)</script>', dotAll: true).allMatches(html)) {
    try {
      final d = jsonDecode(m[1]!);
      final graph = d is Map && d['@graph'] is List ? d['@graph'] as List : [d];
      for (final p in graph) {
        if (p is! Map || p['@type'] != 'Product') continue;
        final o = p['offers'] as Map? ?? {};
        tickets.add(Ticket(htmlToText('${p['name']}'), double.tryParse('${o['price']}')));
        if (!'${o['availability']}'.contains('SoldOut')) soldOut = false;
      }
    } catch (_) {}
  }
  final desc = RegExp(r'class="EventDescricao">(.*?)</section>', dotAll: true).firstMatch(html)?[1] ?? '';
  final slug = Uri.parse(url).pathSegments.last;
  return Event(
    id: 'clube-$slug',
    title: title.replaceAll(RegExp('\\s+em ${RegExp.escape(place.name)}\\s*\$', caseSensitive: false), '').trim(),
    category: category(null, '$title ${htmlToText(desc)}'),
    start: start,
    image: RegExp(r'property="og:image" content="([^"]+)"').firstMatch(html)?[1],
    description: htmlToText(desc),
    venue: Venue(name: venueName, address: address, city: place.name),
    tickets: tickets,
    soldOut: tickets.isNotEmpty && soldOut,
    sources: [Source('Clube do Ingresso', url)],
    detailed: true,
  );
}

class Clube implements EventSource {
  @override
  String get name => 'Clube do Ingresso';

  @override
  Stream<List<Event>> list(Net net) async* {
    // the region lives in the PHP session: open one, choose RS, read the home with it
    final first = await net.post('$_base/hotsite/filtrarEstados',
        headers: {'User-Agent': browserUa, 'Content-Type': 'application/x-www-form-urlencoded'}, body: 'filtrar_estado=${place.uf}');
    final cookie = RegExp(r'PHPSESSID=[^;]+').firstMatch(first.headers['set-cookie'] ?? '')?[0];
    if (cookie == null) throw Exception('Clube do Ingresso: sem sessão');
    final home = await net.text('$_base/', headers: {'Cookie': cookie}) ?? '';
    final paths = {for (final m in RegExp(r'href="(/evento/[a-z0-9-]+)"').allMatches(home)) m[1]!};
    final batch = <Event>[];
    for (final p in paths) {
      final html = await net.text('$_base$p').catchError((_) => null);
      final e = html == null ? null : parseClube(html, '$_base$p');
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
