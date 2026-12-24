// Football in the city from ESPN's public scoreboard: each league's calendar of match days, then
// the matches of each month that has one, in one of the city's stadiums.
import '../event.dart';
import '../net.dart';
import 'source.dart';
import '../place.dart';

const _national = {
  'bra.1': 'Brasileirão',
  'bra.2': 'Série B',
  'bra.copa_do_brazil': 'Copa do Brasil',
  'conmebol.libertadores': 'Libertadores',
  'conmebol.sudamericana': 'Sul-Americana',
};

/// The state championships ESPN covers, and the Northeast cup.
const _regional = {
  'bra.camp.gaucho': ('Gauchão', {'RS'}),
  'bra.camp.paulista': ('Paulistão', {'SP'}),
  'bra.camp.carioca': ('Carioca', {'RJ'}),
  'bra.camp.mineiro': ('Mineiro', {'MG'}),
  'bra.copa_do_nordeste': ('Copa do Nordeste', {'AL', 'BA', 'CE', 'MA', 'PB', 'PE', 'PI', 'RN', 'SE'}),
};

/// Regional competitions: a match there is famous only when a big club plays.
final regionalLeagues = {for (final r in _regional.values) r.$1};

/// The leagues read for the city: the national ones and its state's.
Map<String, String> get _leagues => {
      ..._national,
      for (final r in _regional.entries)
        if (r.value.$2.contains(place.uf)) r.key: r.value.$1,
    };
const _base = 'https://site.api.espn.com/apis/site/v2/sports/soccer/';

/// Where each club sells its tickets.
final _clubs = [
  (RegExp('gr[eê]mio', caseSensitive: false), 'Grêmio', 'https://gremio.ingresse.com/'),
  (RegExp(r'internacional|^inter\b', caseSensitive: false), 'Internacional', 'https://internacional.com.br/'),
  (RegExp('juventude', caseSensitive: false), 'Juventude', 'https://www.juventude.com.br/'),
  (RegExp(r's[aã]o jos[eé]', caseSensitive: false), 'São José', 'https://www.esporteclubesaojose.com.br/'),
];

Event? matchEvent(Map e, String league) {
  final c = (e['competitions'] as List?)?.first as Map?;
  final v = (c?['venue'] as Map?) ?? {};
  if (!place.isNamed((v['address'] as Map?)?['city'] as String?)) return null;
  Map? team(String side) => ((c!['competitors'] as List).firstWhere((t) => t['homeAway'] == side, orElse: () => null) as Map?)?['team'] as Map?;
  final home = team('home');
  final away = team('away');
  if (home == null || away == null) return null;
  final homeName = home['displayName'] as String;
  final awayName = away['displayName'] as String;
  final club = _clubs.where((k) => k.$1.hasMatch(homeName)).firstOrNull ?? _clubs.where((k) => k.$1.hasMatch(awayName)).firstOrNull;
  final leagueName = _national[league] ?? _regional[league]?.$1 ?? 'Futebol';
  return Event(
    id: 'futebol-${e['id']}',
    title: '${home['shortDisplayName'] ?? homeName} x ${away['shortDisplayName'] ?? awayName}',
    category: 'futebol',
    start: DateTime.parse(e['date']),
    image: home['logo'],
    image2: away['logo'],
    description: '$leagueName: $homeName recebe $awayName${v['fullName'] != null ? ' no ${v['fullName']}' : ''}. '
        'Ingressos e preços no site do clube mandante; sócios costumam ter prioridade.',
    venue: Venue(name: v['fullName'], city: place.name),
    performers: [homeName, awayName],
    league: leagueName,
    sources: club != null ? [Source(club.$2, club.$3)] : [],
    detailed: true,
  );
}

class Futebol implements EventSource {
  @override
  String get name => 'Futebol';

  String _ym(DateTime d) => d.toUtc().toIso8601String().substring(0, 7).replaceAll('-', '');

  @override
  Stream<List<Event>> list(Net net) async* {
    final now = DateTime.now();
    for (final league in _leagues.keys) {
      final board = await net.json('$_base$league/scoreboard').catchError((_) => null);
      if (board is! Map) continue;
      final months = <String>{}; // "202701": a month comes in one answer
      for (final l in (board['leagues'] as List? ?? [])) {
        for (final c in (l['calendar'] as List? ?? [])) {
          final d = DateTime.tryParse(c is String ? c : (c['startDate'] ?? c['value'] ?? '') as String);
          if (d != null && d.isAfter(now.subtract(const Duration(days: 1))) && d.isBefore(now.add(const Duration(days: 150)))) months.add(_ym(d));
        }
      }
      final out = <Event>[for (final e in (board['events'] as List? ?? [])) ?matchEvent(e, league)];
      for (final month in months) {
        final d = await net.json('$_base$league/scoreboard?dates=$month').catchError((_) => null);
        for (final e in (d is Map ? d['events'] as List? ?? [] : [])) {
          final m = matchEvent(e, league);
          if (m != null) out.add(m);
        }
      }
      // the board's own matches come again in their month's list: one each
      final ids = <String>{};
      yield [for (final e in out) if (e.start.isAfter(now) && ids.add(e.id)) e];
    }
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
