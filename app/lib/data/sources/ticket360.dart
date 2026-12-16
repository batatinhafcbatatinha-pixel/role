// Ticket360: a page per city whose schema.org ItemList links its events; each event page has a
// full schema.org Event (venue with coordinates, performers, lowest and highest price, image).
// The hour is the doors' ("Abertura: 20h"), the one the site itself shows.
import 'dart:convert';

import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import '../place.dart';

String get _city => 'https://www.ticket360.com.br/cidade/${place.uf.toLowerCase()}/${place.slug}';

Iterable<dynamic> _ld(String html) sync* {
  for (final m in RegExp(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', dotAll: true).allMatches(html)) {
    try {
      final d = jsonDecode(m[1]!);
      yield* d is List ? d : [d];
    } catch (_) {}
  }
}

/// Event links of a city page.
List<String> t360Links(String html) => [
      for (final d in _ld(html))
        if (d is Map && d['@type'] == 'CollectionPage')
          for (final it in ((d['mainEntity'] as Map?)?['itemListElement'] as List? ?? []))
            if (it is Map && it['url'] is String) it['url'] as String,
    ];

/// An event page → event (null if not in the city or cancelled).
Event? parseTicket360(String html, String url) {
  final ev = _ld(html).whereType<Map>().where((d) => '${d['@type']}'.endsWith('Event')).firstOrNull;
  if (ev == null) return null;
  final loc = ev['location'] as Map? ?? {};
  final addr = loc['address'] as Map? ?? {};
  if (!place.isNamed('${addr['addressLocality'] ?? ''}')) return null;
  if ('${ev['eventStatus']}'.contains('Cancelled')) return null;
  final day = '${ev['startDate']}';
  final doors = RegExp(r'Abertura(?: da casa)?:\s*(?:<[^>]+>\s*)*(\d{1,2})h(\d{2})?').firstMatch(html);
  final start = DateTime.tryParse(day.length > 10
      ? day
      : '${day}T${(doors?[1] ?? '21').padLeft(2, '0')}:${doors?[2] ?? '00'}:00${place.tz}');
  if (start == null) return null;
  final geo = loc['geo'] as Map?;
  final offers = ev['offers'] as Map? ?? {};
  final images = ev['image'];
  final id = RegExp(r'/evento/(\d+)/').firstMatch(url)?[1] ?? url;
  final desc = RegExp(r'<meta name="description" content="([^"]*)"').firstMatch(html)?[1] ?? '${ev['description'] ?? ''}';
  final cat = '${ev['@type']} ${RegExp(r'/categoria/\d+/([a-z-]+)').firstMatch(html)?[1] ?? ''}';
  return Event(
    id: 'ticket360-$id',
    title: '${ev['name']}'.trim(),
    category: category(cat.contains('MusicEvent') ? 'show-musica' : cat, '${ev['name']}'),
    start: start,
    timeKnown: doors != null || day.length > 10,
    image: images is List ? images.firstOrNull as String? : images as String?,
    description: htmlToText(desc),
    venue: Venue(
      name: loc['name'],
      address: addr['streetAddress'],
      city: place.name,
      lat: (geo?['latitude'] as num?)?.toDouble(),
      lng: (geo?['longitude'] as num?)?.toDouble(),
    ),
    performers: [for (final p in ev['performer'] as List? ?? []) if (p is Map && p['name'] != null) '${p['name']}'],
    priceFrom: (offers['lowPrice'] as num?)?.toDouble(),
    soldOut: '${offers['availability']}'.contains('SoldOut'),
    sources: [Source('Ticket360', url.replaceFirst(RegExp(r'/composto$'), ''))],
    detailed: true,
  );
}

class Ticket360 implements EventSource {
  @override
  String get name => 'Ticket360';

  @override
  Stream<List<Event>> list(Net net) async* {
    final links = t360Links(await net.text(_city) ?? '');
    final batch = <Event>[];
    for (final u in links) {
      final html = await net.text(u).catchError((_) => null);
      final e = html == null ? null : parseTicket360(html, u);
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
