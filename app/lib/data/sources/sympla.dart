// Sympla (and Sympla Bileto, its big-shows arm): the city's listing is quick and gives the
// cards; each event's page data and tickets (sector, price, half price) come later, as details.
import '../event.dart';
import '../net.dart';
import '../parse.dart';
import '../turbo.dart';
import 'source.dart';
import '../place.dart';

class Sympla implements EventSource {
  @override
  String get name => 'Sympla';

  static String get _list => 'https://www.sympla.com.br/eventos.data?city=${place.slug}-${place.uf.toLowerCase()}&page=';
  static const _bff = 'https://event-page.svc.sympla.com.br/api/event-bff/purchase/event/';

  @override
  Stream<List<Event>> list(Net net) async* {
    var pages = 1;
    for (var p = 1; p <= pages && p <= 40; p++) {
      final body = await net.text('$_list$p');
      if (body == null) break;
      final d = decodeTurbo(body);
      final info = findAll(d, (o) => o.containsKey('totalPages'));
      if (info.isNotEmpty) pages = (info.first['totalPages'] as num).toInt();
      final cards = findAll(d, (o) => o['id'] is String && RegExp(r'^[bd]-\d+$').hasMatch(o['id'] as String) && o['path'] is String);
      if (cards.isEmpty) break;
      yield [for (final c in cards) ?card(c)];
    }
  }

  /// A listing card as an event. Bileto cards are final (their page is a closed app); the others
  /// get details later. Bileto sells big shows and writes the date in the title ("PITTY - 20/03/27"):
  /// the date goes (the card shows it) and the kind is a show unless the title says otherwise.
  static Event? card(Map<String, Object?> c) {
    final title = (c['title'] as String? ?? '').replaceFirst(RegExp(r'\s+-\s+\d{1,2}[/.]\d{1,2}[/.]\d{2,4}\s*$'), '').trim();
    if (title.isEmpty || unwanted('', title)) return null;
    final id = (c['id'] as String).substring(2);
    final bileto = (c['id'] as String).startsWith('b-');
    final starts = c['startsAt'] as num?;
    final ends = c['endsAt'] as num?;
    if (starts == null) return null;
    final price = (c['price'] as Map?)?['from'] as num?;
    return Event(
      id: bileto ? 'bileto-$id' : 'sympla-$id',
      title: title,
      category: category(bileto ? 'show' : '', title),
      start: DateTime.fromMillisecondsSinceEpoch(starts.toInt() * 1000, isUtc: true),
      end: ends != null && ends > starts ? DateTime.fromMillisecondsSinceEpoch(ends.toInt() * 1000, isUtc: true) : null,
      image: c['image'] as String?,
      venue: Venue(city: place.name),
      priceFrom: price != null ? price / 100 : null,
      isFree: c['isFree'] == true,
      soldOut: c['soldOut'] == true,
      sources: [Source(bileto ? 'Sympla Bileto' : 'Sympla', c['path'] as String)],
      detailKey: bileto ? null : id,
      detailed: bileto,
    );
  }

  static DateTime? _time(String? s) => s == null ? null : DateTime.tryParse('${s.replaceFirst(' ', 'T')}${place.tz}');

  @override
  Future<bool> details(Net net, Event e) async {
    final id = e.detailKey;
    if (id == null) return false;
    final ev = await net.json('$_bff$id');
    if (ev is! Map) return false;
    final cat = (ev['eventsCategory'] as Map?)?['slug'] as String? ?? '';
    if (ev['cancelled'] == true || ev['onlineInfo'] != null || unwanted(cat, ev['name'] ?? '')) return false;
    final t = await net.json('$_bff$id/tickets').catchError((_) => null);
    e.tickets = [
      for (final k in (t is Map ? t['tickets'] as List? ?? [] : []))
        if (k['show'] != false && k['isPrivate'] != true)
          Ticket(k['name'] ?? '', k['isFree'] == true ? 0 : ((k['salePriceMonetary'] as Map?)?['decimal'] as num?)?.toDouble()),
    ];
    final a = (ev['eventsAddress'] as Map?) ?? {};
    final geo = a['geolocation'] as Map?;
    final street = [a['address'], a['addressNum']].where((x) => x is String && x.isNotEmpty && x != 'S/N').join(', ');
    e
      ..title = (ev['name'] as String).trim()
      ..category = category(cat, ev['name'])
      ..start = _time(ev['startDate']) ?? e.start
      ..end = _time(ev['endDate']) ?? e.end
      ..image = (ev['images'] as Map?)?['logoLarge'] ?? e.image
      ..description = htmlToText(((ev['details'] as Map?)?['pt'] as Map?)?['text'] ?? ev['detail'])
      ..venue = Venue(
        name: a['name'],
        address: [street, a['neighborhood']].where((x) => x is String && x.isNotEmpty).join(' – '),
        city: a['city'],
        lat: (geo?['latitude'] as num?)?.toDouble(),
        lng: (geo?['longitude'] as num?)?.toDouble(),
      );
    if (ev['newUrl'] is String) e.sources = [Source('Sympla', ev['newUrl'])];
    return true;
  }
}
