// Cinema: what is showing in the city and every session, from Ingresso.com's public content API (the
// one its own site reads; no key). About 200 cities have cinemas there; the city is matched by name
// and state. Sessions are read per film and day only when the person opens a film.
import 'net.dart';
import 'parse.dart' show fold;
import 'place.dart';
import 'store.dart';

const _api = 'https://api-content.ingresso.com/v0';

class Movie {
  Movie({
    required this.id,
    required this.title,
    this.poster,
    this.banner,
    this.synopsis = '',
    this.rating,
    this.minutes,
    this.genres = const [],
    this.preSale = false,
    this.url,
  });

  final String id, title;
  final String? poster, banner, rating, url;
  final String synopsis;
  final int? minutes;
  final List<String> genres;
  final bool preSale;

  static Movie fromJson(Map j) {
    String? image(String type) => [
          for (final i in j['images'] as List? ?? [])
            if (i is Map && i['type'] == type) '${i['url']}',
        ].firstOrNull;
    return Movie(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}'.trim(),
      poster: image('PosterPortrait'),
      banner: image('PosterHorizontal'),
      synopsis: cleanSynopsis('${j['synopsis'] ?? ''}'),
      rating: (j['contentRating'] as String?)?.trim(),
      minutes: int.tryParse('${j['duration'] ?? ''}'),
      genres: [for (final g in j['genres'] as List? ?? []) '$g'],
      preSale: j['inPreSale'] == true || j['inPreSale'] == 'True',
      url: j['siteURL'] as String?,
    );
  }
}

/// The synopsis without the accessibility-app notice and store links some films carry before it
/// ("Este filme possui aplicativo de acessibilidade. Baixe o App em: … Sinopse: Um horticultor…").
String cleanSynopsis(String s) {
  final t = s.replaceAll('\r', '').trim();
  final at = RegExp(r'(^|\n)\s*sinopse\s*:\s*', caseSensitive: false).firstMatch(t);
  final body = at != null ? t.substring(at.end) : t;
  return [
    for (final line in body.split('\n'))
      if (!line.contains(RegExp(r'https?://')) && !line.toLowerCase().contains('aplicativo de acessibilidade')) line,
  ].join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

/// One session: the hour, when it really starts (a 00:01 session belongs to the next day), its
/// kinds ("Dublado", "3D"), the price and where to buy it.
typedef Session = ({String time, DateTime? at, List<String> kinds, double? price, String? url});

/// A cinema's sessions of a film on a day, by room.
class Showing {
  Showing(this.cinema, this.address, this.lat, this.lng, this.rooms);
  final String cinema;
  final String address;
  final double? lat, lng;
  final List<({String room, List<Session> sessions})> rooms;

  /// Whether a session already began (it is not shown, nor sold).
  static bool started(Session s, DateTime now) => s.at != null && s.at!.isBefore(now);

  /// Sessions still to come.
  bool hasComing(DateTime now) => rooms.any((r) => r.sessions.any((s) => !started(s, now)));

  /// The sessions still to come grouped by their kinds ("Dublado · 3D"), in time order.
  Map<String, List<Session>> byKind(DateTime now) {
    final out = <String, List<Session>>{};
    for (final r in rooms) {
      for (final s in r.sessions) {
        if (started(s, now)) continue;
        (out[s.kinds.join(' · ')] ??= []).add(s);
      }
    }
    for (final l in out.values) {
      l.sort((a, b) => a.time.compareTo(b.time));
    }
    return out;
  }
}

/// The kinds worth showing ("Dublado", "Legendado", "3D"); plain 2D ("Normal") says nothing.
List<String> _kinds(Map s) => {
      for (final t in s['types'] as List? ?? [])
        if (t is Map && t['display'] != false && t['name'] != 'Normal') '${t['name']}',
    }.toList();

/// The `sessions/city/…/event/…?date=` answer → one showing per cinema.
List<Showing> parseShowings(Object? json) {
  final out = <Showing>[];
  for (final day in json is List ? json : const []) {
    for (final t in (day as Map)['theaters'] as List? ?? []) {
      final geo = (t as Map)['geolocation'] as Map?;
      out.add(Showing(
        '${t['name']}',
        [
          [t['address'], t['number']].where((x) => x != null && '$x'.isNotEmpty).join(', '),
          t['neighborhood'],
        ].where((x) => x != null && '$x'.isNotEmpty).join(' – '),
        (geo?['lat'] as num?)?.toDouble(),
        (geo?['lng'] as num?)?.toDouble(),
        [
          for (final r in t['rooms'] as List? ?? [])
            (
              room: '${(r as Map)['name'] ?? ''}',
              sessions: [
                for (final s in r['sessions'] as List? ?? [])
                  if (s is Map && s['enabled'] != false)
                    (
                      time: '${s['time']}',
                      at: DateTime.tryParse('${(s['realDate'] as Map?)?['localDate'] ?? (s['date'] as Map?)?['localDate'] ?? ''}'),
                      kinds: _kinds(s),
                      price: (s['price'] as num?)?.toDouble(),
                      url: s['siteURL'] as String?,
                    ),
              ],
            ),
        ],
      ));
    }
  }
  return out;
}

class Cinema {
  Cinema(this.net, [Store? store]) : store = store ?? Store.memory();
  final Net net;
  final Store store;

  List<({String id, String name, String uf})>? _cities;
  final _movies = <String, ({DateTime at, List<Movie> list})>{};

  /// Ingresso's id for the city, or null when it has no cinemas there.
  Future<String?> cityId(City c) async {
    final ids = _kept('ids');
    if (ids[c.label] case final String id) return id; // it does not change
    _cities ??= [
      for (final s in (await net.json('$_api/states') as List? ?? []))
        for (final x in (s as Map)['cities'] as List? ?? [])
          (id: '${(x as Map)['id']}', name: '${x['name']}', uf: '${x['uf']}'),
    ];
    final id = _cities!.where((x) => x.uf == c.uf && fold(x.name) == fold(c.name)).firstOrNull?.id;
    if (id != null) ids[c.label] = id;
    return id;
  }

  /// Films showing (or on presale) in the city, kept for an hour.
  Future<List<Movie>> movies(String cityId, {bool fresh = false}) async {
    final kept = _movies[cityId];
    if (!fresh && kept != null && DateTime.now().difference(kept.at) < const Duration(hours: 1)) return kept.list;
    final d = await net.json('$_api/events/city/$cityId?partnership=home');
    final list = [
      for (final m in d is List ? d : const [])
        // a film no longer playing (and not on presale) has nothing to buy
        if ((m as Map)['isPlaying'] != false || m['inPreSale'] == true) Movie.fromJson(m),
    ]..removeWhere((m) => m.title.isEmpty);
    // showing now first, presales after
    list.sort((a, b) => a.preSale == b.preSale ? 0 : (a.preSale ? 1 : -1));
    _movies[cityId] = (at: DateTime.now(), list: list);
    return list;
  }

  Map<String, Object?> _kept(String what) => (store.cinema[what] ??= <String, Object?>{}) as Map<String, Object?>;

  ({DateTime at, List<String> days})? _keptDays(String key) {
    final k = _kept('days')[key];
    return k is Map ? (at: DateTime.fromMillisecondsSinceEpoch(k['at'] as int), days: (k['days'] as List).cast<String>()) : null;
  }

  /// Forgets the days read more than two days ago, and writes the rest to the phone.
  Future<void> keep() {
    final since = DateTime.now().subtract(const Duration(days: 2)).millisecondsSinceEpoch;
    _kept('days').removeWhere((_, k) => ((k as Map)['at'] as int) < since);
    return store.save();
  }

  /// Days with sessions of the film ("2026-12-17"), from today on (in the city's time), asked
  /// again after [maxAge]. The city's list also names films with no session there (their dates answer 404): none.
  Future<List<String>> days(String cityId, String movieId, {Duration maxAge = const Duration(hours: 1)}) async {
    final key = '$cityId/$movieId';
    final kept = _keptDays(key);
    if (kept != null && DateTime.now().difference(kept.at) < maxAge) return comingDays(kept.days);
    final d = await net.json('$_api/sessions/city/$cityId/event/$movieId/dates?partnership=home', tries: 2);
    final days = [for (final x in d is List ? d : const []) '${(x as Map)['date']}'];
    _kept('days')[key] = {'at': DateTime.now().millisecondsSinceEpoch, 'days': days};
    return comingDays(days);
  }

  /// Whether the film still has sessions in the city: true, false, or null when not yet asked.
  bool? hasSessions(String cityId, String movieId) {
    final kept = _keptDays('$cityId/$movieId');
    return kept == null ? null : comingDays(kept.days).isNotEmpty;
  }

  /// Every cinema's sessions of the film on that day.
  Future<List<Showing>> showings(String cityId, String movieId, String day) async =>
      parseShowings(await net.json('$_api/sessions/city/$cityId/event/$movieId?partnership=home&date=$day'));
}

/// Today in the city's time ("2026-12-17").
String cityToday([DateTime? now]) => (now ?? DateTime.now()).toUtc().add(Duration(hours: place.offset)).toIso8601String().substring(0, 10);

/// The days not yet gone.
List<String> comingDays(List<String> days, [DateTime? now]) {
  final today = cityToday(now);
  return [for (final d in days) if (d.compareTo(today) >= 0) d];
}
