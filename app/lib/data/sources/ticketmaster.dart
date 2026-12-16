// Ticketmaster Brasil: the home lists the events on sale (cards with title, date, link and image).
// Each event page has schema.org data: a single-date event names its city; a tour says
// "Múltiplas datas" and lists "dd/mm · Venue" buttons: a date is the city's when the venue names
// the city, or is one of Porto Alegre's known venues.
// The site gives the day but not the hour.
import 'dart:convert';

import '../event.dart';
import '../net.dart';
import '../parse.dart';
import '../place.dart';
import 'source.dart';
import 'uhuu.dart' show uhuuDate;

const _base = 'https://www.ticketmaster.com.br';

/// Porto Alegre venues, folded, to spot the city's dates in a tour.
const poaVenues = [
  'arena do gremio', 'beira-rio', 'beira rio', 'araujo vianna', 'pepsi on stage', 'bourbon country', 'opiniao',
  'teatro do sesi', 'amrigs', 'teatro ciee', 'gigantinho', 'theatro sao pedro', 'salao de atos', 'multipalco',
  'dante barone', 'renascenca', 'fiergs', 'gasometro', 'cais maua', 'por do sol', 'parque harmonia',
  'jockey club do rio grande', 'hipodromo do cristal', 'teatro unisinos', 'auditorio da puc', 'teatro da puc',
];

bool isPoaVenue(String name) {
  final f = fold(name);
  return poaVenues.any(f.contains);
}

/// Words in an event's slug that tell its city, so other cities' pages are skipped without a visit.
const _slugCities = {
  'sao-paulo': 'São Paulo', 'rio-de-janeiro': 'Rio de Janeiro', '-rj': 'Rio de Janeiro', 'curitiba': 'Curitiba',
  'belo-horizonte': 'Belo Horizonte', 'recife': 'Recife', 'florianopolis': 'Florianópolis',
  'ribeirao-preto': 'Ribeirão Preto', 'qualistage': 'Rio de Janeiro', 'ruth-escobar': 'São Paulo',
  'brava-arena': 'Rio de Janeiro', 'tokio-marine': 'São Paulo', 'cine-lido': 'Curitiba', 'suhai': 'São Paulo',
  '-poa': 'Porto Alegre', 'porto-alegre': 'Porto Alegre',
};

/// Whether a page named by `slug` is surely in another city.
bool otherCity(String slug) {
  final cities = {for (final e in _slugCities.entries) if (slug.contains(e.key)) e.value};
  return cities.isNotEmpty && !cities.any(place.isNamed);
}

/// Whether a tour button's venue is in the city.
bool cityVenue(String venue) => fold(venue).contains(fold(place.name)) || (place == portoAlegre && isPoaVenue(venue));

typedef TmCard = ({String slug, String title, String? image});

/// The home's cards (as the page embeds them in its JSON).
List<TmCard> tmCards(String html) {
  final out = <TmCard>[];
  final seen = <String>{};
  for (final m in RegExp(r'\{"title":"((?:[^"\\]|\\.)*)","line1":"(?:[^"\\]|\\.)*".*?"link":"\.\./event/([a-z0-9-]+)","imgUrl":"([^"]*)"').allMatches(html)) {
    if (!seen.add(m[2]!)) continue;
    out.add((slug: m[2]!, title: jsonDecode('"${m[1]}"') as String, image: m[3]!.isEmpty ? null : m[3]));
  }
  return out;
}

/// Next date with this day/month, from the page's "dd/mm".
DateTime _dayMonth(int d, int m) {
  final now = DateTime.now();
  var y = now.year;
  if (DateTime(y, m, d).isBefore(DateTime(now.year, now.month, now.day))) y++;
  return DateTime.parse('$y-${'$m'.padLeft(2, '0')}-${'$d'.padLeft(2, '0')}T21:00:00${place.tz}');
}

/// An event page → its dates in the city.
List<Event> parseTicketmaster(String html, String slug, {String? image}) {
  Map? ld;
  for (final m in RegExp(r'<script[^>]*ld\+json[^>]*>(.*?)</script>', dotAll: true).allMatches(html)) {
    try {
      final d = jsonDecode(m[1]!);
      if (d is Map && d['@type'] == 'Event') ld = d;
    } catch (_) {}
  }
  if (ld == null) return [];
  final url = '$_base/event/$slug';
  final name = '${ld['name']}'.replaceAll(RegExp('\\s*[-|–]\\s*${RegExp.escape(place.name)}\\s*\$', caseSensitive: false), '').trim();
  final loc = ld['location'] as Map? ?? {};
  final addr = loc['address'] as Map? ?? {};
  final img = image ?? RegExp(r'og:image" content="([^"]+)"').firstMatch(html)?[1];
  final desc = RegExp(r'<meta name="description" content="([^"]*)"').firstMatch(html)?[1];
  Event make(DateTime start, String? venue, String key) => Event(
        id: 'ticketmaster-$slug$key',
        title: name,
        category: category(null, name),
        start: start,
        timeKnown: false,
        image: img,
        description: desc == null ? '' : htmlToText(desc),
        venue: Venue(name: venue == null ? null : htmlToText(venue).trim(), address: addr['streetAddress'], city: place.name),
        sources: [Source('Ticketmaster', url)],
        detailed: true,
      );

  final here = place.isNamed('${addr['addressLocality'] ?? ''}');
  if (here) {
    final start = uhuuDate('${ld['description']}', '21:00');
    if (start != null) return [make(start, loc['name'], '')];
    // single venue, several days: fall through to the buttons
  }
  final out = <Event>[];
  final seen = <String>{};
  final text = html.replaceAll(r'\u003c', '<').replaceAll(r'\u003e', '>');
  for (final m in RegExp(r'(\d{2})/(\d{2})\s*[·•●|-]\s*([^<\n"\\]{3,60})').allMatches(text)) {
    final venue = htmlToText(m[3]!).trim();
    if (!(here || cityVenue(venue)) || !seen.add('${m[1]}${m[2]}')) continue;
    out.add(make(_dayMonth(int.parse(m[1]!), int.parse(m[2]!)), venue, '-${m[2]}${m[1]}'));
  }
  return out;
}

class Ticketmaster implements EventSource {
  @override
  String get name => 'Ticketmaster';

  @override
  Stream<List<Event>> list(Net net) async* {
    final home = await net.text('$_base/') ?? '';
    final cards = tmCards(home);
    if (cards.isEmpty) throw Exception('Ticketmaster: página sem eventos');
    final batch = <Event>[];
    for (final c in cards) {
      if (otherCity(c.slug)) continue;
      final html = await net.text('$_base/event/${c.slug}').catchError((_) => null);
      if (html == null) continue;
      batch.addAll(parseTicketmaster(html, c.slug, image: c.image).where((e) => !unwanted(null, e.title)));
      if (batch.length >= 3) {
        yield [...batch];
        batch.clear();
      }
    }
    if (batch.isNotEmpty) yield batch;
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
