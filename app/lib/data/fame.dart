// "Really famous", each one among its own: an act is measured against its genre, not against all
// music (270 thousand Deezer fans are a giant of metal and nobody special in pop), a comedian against
// comedy, and an act from the city's own state needs far less (a band that fills any
// room at home may be unknown in the next state). No artist is named in the code: whoever a site lists
// is looked up. Where the numbers come from:
// - Deezer: fans, and the genre of the albums;
// - Wikipedia in Portuguese: what the name is, where it is from (the article's categories: "Bandas de
//   Porto Alegre", "Humoristas de stand-up do Brasil") and how much it is read;
// - Wikidata (followers on the networks) and the news, for who the others leave in doubt.
// What was found about a name is kept for a month, on the phone, and judged again for each city; a
// lookup that fails (no network, a site asking to wait) throws and is not remembered.
import 'net.dart';
import 'parse.dart';
import 'place.dart';
import 'store.dart';

class FameRules {
  /// Deezer fans that make an act big in the whole country, by Deezer's genre.
  static const fansByGenre = {
    132: 250000, 80: 250000, 116: 250000, 472: 250000, 122: 250000, 186: 250000, // pop, sertanejo, rap, funk, reggaeton, gospel
    79: 200000, 76: 200000, // samba and pagode, axé and forró
    152: 150000, 85: 150000, 144: 150000, 106: 150000, 113: 150000, // rock, alternative, reggae, electronic, dance
    464: 100000, 78: 100000, 165: 100000, 169: 100000, // metal, MPB, R&B, soul
    466: 50000, 129: 40000, 153: 40000, 98: 25000, // folk, jazz, blues, classical
  };
  /// The genre is not known: as rock.
  static const fansUnknown = 150000;
  /// With so many it is famous whatever the genre.
  static const fansAny = 250000;
  /// Part of its genre's fans that is enough for who also has an encyclopedia article.
  static const withArticle = 0.4;
  /// ... and for who is from the state, by how big the state's own scene is.
  static const local = 0.05;
  static const localBig = {'SP': 0.25, 'RJ': 0.2, 'MG': 0.12, 'BA': 0.1};
  /// Fans on a music service that only a well known comedian has.
  static const fansComedy = 1500;
  /// Readers a day of the article: musicians, other people and shows, and (times [local]) locals.
  static const viewsMusic = 80;
  static const viewsOther = 200;
  static const viewsLocal = 200;
  static const viewsEn = 2500;
  static const followers = 1000000;
  static const news30d = 20;
  /// News in a year: of a comedian; and of a local (times [local]), most of whose news name the place.
  static const newsComedy = 40;
  static const newsLocal = 160;
  static const newsLocalPart = 0.4;
  /// A name with no article in Portuguese is looked up in English only with this many Deezer fans:
  /// a foreign act known here has them, a local course or party does not.
  static const fansForEn = 1000;
}

final _music = RegExp(
    r'\bcantor|\bbandas?\b|grupos? (musica|de )|\bduplas?\b|\bmusic[oa]s?\b|rapper|compositor|cantautor|\bdjs?\b|baterista|guitarrista|baixista|pianista|violinista|acordeonista|orquestra');
final _comedy = RegExp(r'humorista|comediante|stand-up');
final _other = RegExp(
    r'\bator(es)?\b|atriz|apresentador|youtuber|influenciador|\bclubes?\b|times? de futebol|\bcircos?\b|companhias?\b|espetaculo|\bmusica(l|is)\b|desenhos? animad|pecas? de teatro');

/// Categories that name a place or a trade without saying the person is from there or does it.
final _noise = RegExp(r'^(alunos|professores|mortes|mortos|artistas d|brasileiros de|nascidos|pessoas|membros|futebolistas|recordistas)|formadas em|extint|telenovela|filmes');

const _demonyms = {
  'RS': 'gauch', 'SC': 'catarinens', 'PR': 'paranaens', 'SP': 'paulista', 'RJ': 'carioca', 'MG': 'mineir', 'ES': 'capixaba',
  'BA': 'baian', 'SE': 'sergipan', 'AL': 'alagoan', 'PE': 'pernambucan', 'PB': 'paraiban', 'RN': 'potiguar', 'CE': 'cearens',
  'PI': 'piauiens', 'MA': 'maranhens', 'PA': 'paraens', 'AM': 'amazonens', 'GO': 'goian', 'DF': 'brasiliens',
};

/// Whether an article's text (folded description and categories) says it is from the city or its state.
bool fromHere(String text, City c) {
  final state = fold(c.state), demonym = _demonyms[c.uf];
  // "do Pará", not "para"; Mato Grosso, not Mato Grosso do Sul
  return RegExp('\\b(d[aeo]|em|n[ao]) (${RegExp.escape(state)}(?! do sul)|${RegExp.escape(fold(c.name))})\\b').hasMatch(text) ||
      (demonym != null && RegExp('\\b$demonym').hasMatch(text));
}

/// Where a one-word title is more likely a play than a singer of that name.
const _stage = {'teatro', 'comedia', 'infantil', 'circo'};

class Fame {
  Fame(this.net, this.store);
  final Net net;
  final Store store;
  static const _ttl = Duration(days: 30);
  /// Bumped when the rules change, so the events are judged again.
  static const version = 4;
  final _wiki = {'User-Agent': appUa};

  String _key(String name) => fold(name).replaceAll(RegExp(r'\s+'), ' ').trim();

  /// To compare names: "Júnior" is "Jr.", and "Grupo X", "Banda X" are X.
  String _bare(String s) {
    final f = fold(s).replaceAll(RegExp(r'\bjunior\b'), 'jr').replaceAll(RegExp(r'\be\b|&'), ' ');
    final short = f.replaceFirst(RegExp(r'^\s*(grupo|banda|dupla)\s+'), '');
    return short.replaceAll(RegExp(r'[^a-z0-9]+'), '');
  }

  bool _oneWord(String name) => !name.trim().contains(RegExp(r'\s'));

  /// What is known about [name], to be filled in: a kept answer, or a new one.
  Map<String, Object?> _facts(String name) {
    final kept = store.fame[_key(name)];
    if (kept != null && kept['v'] == version && DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(kept['at'] as int)) < _ttl) return kept;
    return {'v': version, 'at': DateTime.now().millisecondsSinceEpoch};
  }

  void _keep(String name, Map<String, Object?> f) => store.fame[_key(name)] = f;

  /// Fans and genres. Of the artists with that very name, the one with more fans.
  Future<void> _deezer(String name, Map<String, Object?> f) async {
    if (f['fans'] == null) {
      final d = await net.json('https://api.deezer.com/search/artist?q=${Uri.encodeQueryComponent(name)}&limit=10', tries: 2);
      if (d is Map && d['error'] != null) throw Exception('Deezer: ${d['error']}'); // too many calls: it says so with a 200
      Map? best;
      final found = d is Map ? d['data'] as List? ?? [] : [];
      for (final a in found) {
        if (_bare(a['name'] ?? '') == _bare(name) && ((a['nb_fan'] ?? 0) as num) > ((best?['nb_fan'] ?? -1) as num)) best = a as Map;
      }
      // billed by the first name alone: the first result, if it begins with that name and is a big act
      final first = found.firstOrNull as Map?;
      if (best == null && _oneWord(name) && fold('${first?['name']}').startsWith('${fold(name)} ') && ((first?['nb_fan'] ?? 0) as num) >= 100000) {
        best = first;
        f['guess'] = true;
      }
      f['fans'] = ((best?['nb_fan'] ?? 0) as num).toInt();
      f['id'] = best?['id'];
      _keep(name, f);
    }
    final fans = f['fans'] as int;
    // the genre only matters between a local act's fans and those that are enough in any genre
    if (f['genres'] == null && f['id'] != null && fans >= 1000 && fans < FameRules.fansAny) {
      final d = await net.json('https://api.deezer.com/artist/${f['id']}/albums?limit=50', tries: 2);
      if (d is Map && d['error'] != null) throw Exception('Deezer: ${d['error']}');
      final n = <int, int>{};
      for (final a in (d is Map ? d['data'] as List? ?? [] : [])) {
        final g = ((a['genre_id'] ?? 0) as num).toInt();
        if (FameRules.fansByGenre.containsKey(g)) n[g] = (n[g] ?? 0) + 1;
      }
      f['genres'] = (n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!))).take(2).toList();
    }
  }

  /// Fans that make this act big in its genre (its two main ones: whichever asks for less).
  int _bar(Map<String, Object?> f) {
    final bars = [for (final g in (f['genres'] as List? ?? [])) FameRules.fansByGenre[g] ?? FameRules.fansUnknown];
    return bars.isEmpty ? FameRules.fansUnknown : bars.reduce((a, b) => a < b ? a : b);
  }

  /// By Deezer alone: one or two quick calls, so most famous names show within a minute.
  String? _byFans(String name, String category, Map<String, Object?> f) {
    final fans = f['fans'] as int;
    if (category == 'comedia' && !_oneWord(name) && fans >= FameRules.fansComedy) return '$fans fãs no Deezer, no humor';
    // a play with a woman's name is not the singer of that name
    if (_oneWord(name) && _stage.contains(category)) return null;
    // a workshop ("Oficina") is not the band whose name begins with that word
    if (f['guess'] == true && category != 'show') return null;
    return fans >= FameRules.fansAny || fans >= _bar(f) ? '$fans fãs no Deezer' : null;
  }

  /// The article about [name], as facts; with an empty text when there is none.
  Future<Map<String, Object?>> _article(String lang, String name) async {
    final q = 'https://$lang.wikipedia.org/w/api.php?action=query&format=json&generator=search'
        '&gsrsearch=${Uri.encodeQueryComponent(name)}&gsrlimit=3&redirects=1'
        '&prop=pageprops|description|categories|pageviews&clshow=!hidden&cllimit=max&pvipdays=30';
    final d = await net.json(q, headers: _wiki, tries: 2);
    final pages = ((d is Map ? ((d['query'] as Map?)?['pages'] as Map?) : null) ?? {}).values.toList()
      ..sort((a, b) => ((a['index'] ?? 0) as num).compareTo((b['index'] ?? 0) as num));
    String words(String s) => fold(s).replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
    final want = words(name);
    for (final p in pages) {
      final title = words((p['title'] as String).replaceAll(RegExp(r'\(.*?\)'), ''));
      if (_bare(title) != _bare(want) && !(title.startsWith('$want ') && !_oneWord(want))) continue;
      final props = (p['pageprops'] as Map?) ?? {};
      if (props.containsKey('disambiguation')) continue;
      final cats = [
        for (final c in (p['categories'] as List? ?? [])) fold('${c['title']}'.replaceFirst(RegExp(r'^[^:]*:'), '')),
      ].where((c) => !_noise.hasMatch(c));
      final text = [fold(p['description'] ?? ''), ...cats].join('; ');
      // a soap opera of that name is not who plays: the next result may be
      if (lang == 'pt' && ![_music, _comedy, _other].any((k) => k.hasMatch(text))) continue;
      final views = [for (final v in ((p['pageviews'] as Map?) ?? {}).values) ((v ?? 0) as num).toInt()];
      return {
        'text': text.length > 1200 ? text.substring(0, 1200) : text,
        'views': views.isEmpty ? 0 : (views.reduce((a, b) => a + b) / views.length).round(),
        'lang': lang,
        'qid': props['wikibase_item'],
      };
    }
    return {'text': ''};
  }

  Future<int> _followers(String? qid) async {
    if (qid == null) return 0;
    final d = await net.json('https://www.wikidata.org/wiki/Special:EntityData/$qid.json', headers: _wiki, tries: 2);
    final claims = (d is Map ? ((((d['entities'] as Map?)?[qid] as Map?)?['claims']) as Map?) : null) ?? {};
    var most = 0;
    for (final c in (claims['P8687'] as List? ?? [])) {
      final n = num.tryParse('${(c['mainsnak']?['datavalue']?['value'] as Map?)?['amount'] ?? 0}')?.toInt() ?? 0;
      if (n > most) most = n;
    }
    return most;
  }

  Future<int> _news(String name, {String and = '', String since = '30d'}) async {
    final q = Uri.encodeQueryComponent('"$name"$and when:$since');
    final body = await net.text('https://news.google.com/rss/search?q=$q&hl=pt-BR&gl=BR&ceid=BR:pt-419', tries: 2);
    return RegExp('<item>').allMatches(body ?? '').length;
  }

  /// For who has no article, or one few read: a comedian much in the news, or someone whose news are
  /// mostly from here (measured: 11 of 15 name the state for a band from it, 3 of 77 for one next door).
  Future<String?> _byYearNews(String name, String category, Map<String, Object?> f) async {
    final share = FameRules.localBig[place.uf] ?? FameRules.local;
    final comedy = category == 'comedia';
    if (_oneWord(name) || !(comedy || (category == 'show' && (f['fans'] as int) >= _bar(f) * share))) return null;
    final year = (f['year'] ??= await _news(name, since: '1y')) as int;
    // a play's title may be a saying ("Aos trancos e barrancos"): only what can be somebody's name
    final person = name.trim().split(RegExp(r'\s+')).length <= 3 && !RegExp(r'^(aos?|as?|os?|n[ao]s?|d[aeo]s?|em|uma?|que|como|quem)\s').hasMatch(fold(name).trim());
    if (comedy && person && year >= FameRules.newsComedy) return '$year notícias em um ano, no humor';
    if (year < FameRules.newsLocal * share) return null;
    final here = (f['year${place.uf}'] ??= await _news(name, and: ' ("${place.name}" OR "${place.state}")', since: '1y')) as int;
    return here >= FameRules.newsLocal * share && here >= year * FameRules.newsLocalPart ? 'conhecido em ${place.state}' : null;
  }

  /// Why [name] is famous, by its fans alone, or null when that does not settle it.
  Future<String?> quick(String name, {String category = 'show'}) async {
    final f = _facts(name);
    await _deezer(name, f);
    _keep(name, f);
    return _byFans(name, category, f);
  }

  /// Whether the fans leave a doubt worth settling before the other names.
  bool promising(String name, String category) => category == 'comedia' || ((store.fame[_key(name)]?['fans'] as int?) ?? 0) >= 2000;

  /// Why [name] is famous here ("1639728 fãs no Deezer"), or null. Throws when a lookup failed.
  Future<String?> why(String name, {String category = 'show'}) async {
    final byFans = await quick(name, category: category);
    if (byFans != null) return byFans;
    final f = _facts(name);
    final fans = f['fans'] as int;
    if (f['text'] == null) {
      var a = await _article('pt', name);
      if (a['text'] == '' && fans >= FameRules.fansForEn) a = await _article('en', name);
      f.addAll(a);
    }
    final text = f['text'] as String;
    if (text.isEmpty) return _byYearNews(name, category, f);
    final views = f['views'] as int;
    if (f['lang'] == 'en') return views >= FameRules.viewsEn ? '$views visitas/dia na Wikipédia em inglês' : null;

    if (_comedy.hasMatch(text)) return 'humorista com artigo na Wikipédia';
    final music = _music.hasMatch(text);
    if (music && _oneWord(name) && _stage.contains(category)) return null;
    if (views >= (music ? FameRules.viewsMusic : FameRules.viewsOther)) return '$views visitas/dia na Wikipédia';
    final share = FameRules.localBig[place.uf] ?? FameRules.local;
    if (music && fans >= _bar(f) * FameRules.withArticle) return '$fans fãs no Deezer, no seu gênero';
    if (fromHere(text, place) && ((music && fans >= _bar(f) * share) || views >= FameRules.viewsLocal * share)) return 'conhecido em ${place.state}';

    final byNews = await _byYearNews(name, category, f);
    if (byNews != null) return byNews;

    final followers = (f['followers'] ??= await _followers(f['qid'] as String?)) as int;
    if (followers >= FameRules.followers) return '$followers seguidores nas redes';
    if (_oneWord(name)) return null; // the news would be about the word
    final news = (f['news'] ??= await _news(name)) as int;
    return news >= FameRules.news30d ? '$news notícias em 30 dias' : null;
  }
}
