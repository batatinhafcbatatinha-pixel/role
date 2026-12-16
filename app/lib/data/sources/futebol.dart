// Football in Porto Alegre (Grêmio, Inter and visitors) from ESPN's public scoreboard: each
// league's calendar of match days, then the matches of each coming day in a Porto Alegre stadium.
import '../event.dart';
import '../net.dart';
import 'source.dart';

const _leagues = {
  'bra.1': 'Brasileirão',
  'bra.camp.gaucho': 'Gauchão',
  'bra.copa_do_brazil': 'Copa do Brasil',
  'conmebol.libertadores': 'Libertadores',
  'conmebol.sudamericana': 'Sul-Americana',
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
  if (!RegExp('porto alegre', caseSensitive: false).hasMatch(((v['address'] as Map?)?['city'] as String?) ?? '')) return null;
  Map? team(String side) => ((c!['competitors'] as List).firstWhere((t) => t['homeAway'] == side, orElse: () => null) as Map?)?['team'] as Map?;
  final home = team('home');
  final away = team('away');
  if (home == null || away == null) return null;
  final homeName = home['displayName'] as String;
  final awayName = away['displayName'] as String;
  final club = _clubs.where((k) => k.$1.hasMatch(homeName)).firstOrNull ?? _clubs.where((k) => k.$1.hasMatch(awayName)).firstOrNull;
  final leagueName = _leagues[league] ?? 'Futebol';
  return Event(
    id: 'futebol-${e['id']}',
    title: '${home['shortDisplayName'] ?? homeName} x ${away['shortDisplayName'] ?? awayName}',
    category: 'futebol',
    start: DateTime.parse(e['date']),
    image: home['logo'],
    image2: away['logo'],
    description: '$leagueName: $homeName recebe $awayName${v['fullName'] != null ? ' no ${v['fullName']}' : ''}. '
        'Ingressos e preços no site do clube mandante; sócios costumam ter prioridade.',
    venue: Venue(name: v['fullName'], city: 'Porto Alegre'),
    performers: [homeName, awayName],
    league: leagueName,
    sources: club != null ? [Source(club.$2, club.$3)] : [],
    detailed: true,
  );
}

class Futebol implements EventSource {
  @override
  String get name => 'Futebol';

  String _ymd(DateTime d) => d.toUtc().toIso8601String().substring(0, 10).replaceAll('-', '');

  @override
  Stream<List<Event>> list(Net net) async* {
    final now = DateTime.now();
    for (final league in _leagues.keys) {
      final board = await net.json('$_base$league/scoreboard').catchError((_) => null);
      if (board is! Map) continue;
      final days = <String>{};
      for (final l in (board['leagues'] as List? ?? [])) {
        for (final c in (l['calendar'] as List? ?? [])) {
          final d = DateTime.tryParse(c is String ? c : (c['startDate'] ?? c['value'] ?? '') as String);
          if (d != null && d.isAfter(now.subtract(const Duration(days: 1))) && d.isBefore(now.add(const Duration(days: 150)))) days.add(_ymd(d));
        }
      }
      final out = <Event>[for (final e in (board['events'] as List? ?? [])) ?matchEvent(e, league)];
      for (final day in days) {
        final d = await net.json('$_base$league/scoreboard?dates=$day').catchError((_) => null);
        for (final e in (d is Map ? d['events'] as List? ?? [] : [])) {
          final m = matchEvent(e, league);
          if (m != null) out.add(m);
        }
      }
      // the board's own matches come again in their day's list: one each
      final ids = <String>{};
      yield [for (final e in out) if (e.start.isAfter(now) && ids.add(e.id)) e];
    }
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
