// "Really famous": many fans on Deezer, or an encyclopedia article about a person, band, club or
// show plus recent news, many Wikipedia readers or many followers (Instagram, X, YouTube counts that
// Wikidata records). News and readers count only for a name with such an article, and news only for
// names of two words or more: a one-word name ("Batida", "Réveillon") is also a common word, and
// the news are about the word. Each name is looked up once a month, on the phone, and remembered;
// a lookup that fails (no network, a site asking to wait) throws and is not remembered, so it is asked again.
import 'net.dart';
import 'parse.dart';
import 'store.dart';

class FameRules {
  static const deezerFans = 400000;
  static const news30d = 20;
  static const followers = 1000000;
  static const viewsPt = 300;
  static const viewsEn = 2500;
  /// A name with no article in Portuguese is looked up in English only with this many Deezer fans:
  /// a foreign act known here has them, a local course or party does not.
  static const fansForEn = 1000;
}

const _kinds = {
  'Q5', 'Q215380', 'Q5741069', 'Q2088357', 'Q9212979', 'Q1153084', 'Q281643', // people and bands
  'Q476028', 'Q103229495', 'Q847017', // clubs
  'Q14514600', 'Q1063801', 'Q2416217', 'Q25379', 'Q2743', 'Q182832', // circus, shows, plays, musicals
  'Q16010345', 'Q838795', 'Q1259759',
};
final _description = RegExp(
    r'cantor|cantora|banda|grupo musical|dupla|musico|rapper|compositor|humorista|comediante|ator|atriz|apresentador|youtuber|influenciador|clube|time de futebol|circo|companhia|orquestra|\bdj\b|baterista|guitarrista|pianista|violinista|espetaculo|musical|desenho animado');

class Fame {
  Fame(this.net, this.store);
  final Net net;
  final Store store;
  static const _ttl = Duration(days: 30);
  /// Bumped when the rules change, so answers kept on the phone are asked again.
  static const version = 3;
  final _wiki = {'User-Agent': appUa};

  String _key(String name) => fold(name).replaceAll(RegExp(r'\s+'), ' ').trim();
  String _bare(String s) => fold(s).replaceAll(RegExp(r'[^a-z0-9]+'), '');

  Future<int> _deezer(String name) async {
    final d = await net.json('https://api.deezer.com/search/artist?q=${Uri.encodeQueryComponent(name)}&limit=5', tries: 2);
    for (final a in (d is Map ? d['data'] as List? ?? [] : [])) {
      if (_bare(a['name'] ?? '') == _bare(name)) return (a['nb_fan'] as num?)?.toInt() ?? 0;
    }
    return 0;
  }

  Future<({String title, String? qid, String description})?> _article(String lang, String name) async {
    final q = 'https://$lang.wikipedia.org/w/api.php?action=query&format=json&generator=search'
        '&gsrsearch=${Uri.encodeQueryComponent(name)}&gsrlimit=3&prop=pageprops|description&redirects=1';
    final d = await net.json(q, headers: _wiki, tries: 2);
    final pages = ((d is Map ? ((d['query'] as Map?)?['pages'] as Map?) : null) ?? {}).values.toList()
      ..sort((a, b) => ((a['index'] ?? 0) as num).compareTo((b['index'] ?? 0) as num));
    final want = fold(name).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    for (final p in pages) {
      final title = fold(p['title']).replaceAll(RegExp(r'\(.*?\)'), '').replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
      if (title != want && !(title.startsWith('$want ') && want.split(' ').length >= 2)) continue;
      final props = (p['pageprops'] as Map?) ?? {};
      if (props.containsKey('disambiguation')) continue;
      return (title: p['title'] as String, qid: props['wikibase_item'] as String?, description: (p['description'] ?? '') as String);
    }
    return null;
  }

  Future<({List<String> kinds, int followers})> _entity(String? qid) async {
    if (qid == null) return (kinds: <String>[], followers: 0);
    final d = await net.json('https://www.wikidata.org/wiki/Special:EntityData/$qid.json', headers: _wiki, tries: 2);
    final claims = (d is Map ? ((((d['entities'] as Map?)?[qid] as Map?)?['claims']) as Map?) : null) ?? {};
    final kinds = [for (final c in (claims['P31'] as List? ?? [])) ((c['mainsnak']?['datavalue']?['value'] as Map?)?['id'] as String?) ?? ''];
    var followers = 0;
    for (final c in (claims['P8687'] as List? ?? [])) {
      final n = num.tryParse('${(c['mainsnak']?['datavalue']?['value'] as Map?)?['amount'] ?? 0}')?.toInt() ?? 0;
      if (n > followers) followers = n;
    }
    return (kinds: kinds, followers: followers);
  }

  Future<int> _views(String lang, String title) async {
    String ymd(DateTime d) => d.toIso8601String().substring(0, 10).replaceAll('-', '');
    final end = DateTime.now().subtract(const Duration(days: 1));
    final start = end.subtract(const Duration(days: 60));
    final url = 'https://wikimedia.org/api/rest_v1/metrics/pageviews/per-article/$lang.wikipedia/all-access/user/'
        '${Uri.encodeComponent(title.replaceAll(' ', '_'))}/daily/${ymd(start)}/${ymd(end)}';
    final d = await net.json(url, headers: _wiki, tries: 2);
    final items = d is Map ? d['items'] as List? ?? [] : [];
    if (items.isEmpty) return 0;
    return (items.fold<num>(0, (s, i) => s + (i['views'] as num)) / 61).round();
  }

  Future<int> _news(String name) async {
    final q = Uri.encodeQueryComponent('"$name" when:30d');
    final body = await net.text('https://news.google.com/rss/search?q=$q&hl=pt-BR&gl=BR&ceid=BR:pt-419', tries: 2);
    return RegExp('<item>').allMatches(body ?? '').length;
  }

  /// Why `name` is famous ("1639728 fãs no Deezer"), or null. Cached for 30 days. Throws when a lookup failed.
  Future<String?> why(String name) async {
    final key = _key(name);
    final cached = store.fame[key];
    if (cached != null && cached['v'] == version && DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(cached['at'] as int)) < _ttl) {
      return cached['why'] as String?;
    }
    String? why;
    final fans = await _deezer(name);
    if (fans >= FameRules.deezerFans) why = '$fans fãs no Deezer';
    for (final lang in ['pt', 'en']) {
      if (why != null || (lang == 'en' && fans < FameRules.fansForEn)) break;
      final a = await _article(lang, name);
      if (a == null) continue;
      final e = await _entity(a.qid);
      if (!(e.kinds.any(_kinds.contains) || _description.hasMatch(fold(a.description)))) continue;
      final views = await _views(lang, a.title);
      if (views >= (lang == 'pt' ? FameRules.viewsPt : FameRules.viewsEn)) {
        why = '$views visitas/dia na Wikipédia';
      } else if (e.followers >= FameRules.followers) {
        why = '${e.followers} seguidores nas redes';
      } else if (name.trim().split(RegExp(r'\s+')).length >= 2) {
        final news = await _news(name);
        if (news >= FameRules.news30d) why = '$news notícias em 30 dias';
      }
    }
    store.fame[key] = {'why': why, 'at': DateTime.now().millisecondsSinceEpoch, 'v': version};
    return why;
  }
}
