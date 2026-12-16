// Ingresse: its public search (the one the site uses) lists the state's coming events with
// venue, coordinates, poster and every session. Prices only show inside the purchase flow,
// so these cards say "Preço no site".
import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import '../place.dart';

String get _search => 'https://event-search.ingresse.com/1?state=${place.uf}&from=now';

/// One search hit → one event per coming session in the city.
List<Event> ingresseEvents(Map s) {
  final where = s['place'] as Map? ?? {};
  if (!place.isNamed('${where['city'] ?? ''}')) return [];
  final title = '${s['title'] ?? ''}'.trim();
  if (title.isEmpty || unwanted(null, title)) return [];
  final cats = [for (final c in s['categories'] as List? ?? []) '${(c as Map)['slug'] ?? c['name']}'].join(' ');
  final desc = htmlToText('${s['description'] ?? ''}');
  final loc = where['location'] as Map?;
  final poster = s['poster'] as Map?;
  final url = 'https://www.ingresse.com/${s['slug']}';
  final now = DateTime.now();
  final out = <Event>[];
  for (final ses in s['sessions'] as List? ?? []) {
    final start = DateTime.tryParse('${(ses as Map)['dateTime']}');
    if (start == null || start.isBefore(now.subtract(const Duration(hours: 5)))) continue;
    out.add(Event(
      id: 'ingresse-${s['id']}-${ses['id']}',
      title: title,
      category: category(cats, '$title $desc'),
      start: start,
      image: poster?['large'] ?? poster?['medium'],
      description: desc,
      venue: Venue(
        name: where['name'],
        address: where['street'],
        city: place.name,
        lat: (loc?['lat'] as num?)?.toDouble(),
        lng: (loc?['lon'] as num?)?.toDouble(),
      ),
      soldOut: '${ses['status']}' == 'soldout',
      sources: [Source('Ingresse', url)],
      detailed: true,
    ));
  }
  return out;
}

class Ingresse implements EventSource {
  @override
  String get name => 'Ingresse';

  @override
  Stream<List<Event>> list(Net net) async* {
    // the search ignores `size` and answers 20 at a time: walk the pages with `offset`
    for (var offset = 0; offset < 400; offset += 20) {
      final d = await net.json('$_search&offset=$offset');
      final hits = ((d as Map?)?['data'] as Map?)?['hits'] as List? ?? [];
      yield [for (final h in hits) ...ingresseEvents((h as Map)['_source'] as Map? ?? {})];
      if (hits.length < 20) break;
    }
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
