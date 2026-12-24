// What ticket sites write in free text, turned into fields: half price, seniors, "1 kg of food"
// tickets, accessibility (PCD), the opening act, the category and who performs.
import 'dart:typed_data';

import 'event.dart';
import 'place.dart';

/// Lower-case accented letters (U+00E0 à … U+00FC ü) and the plain letter each folds to; 0 keeps it
/// (å, æ, ð, ÷, ø).
final _accents = () {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüçñ';
  const to = 'aaaaaeeeeiiiiooooouuuucn';
  final t = List<int>.filled(0xFC - 0xE0 + 1, 0);
  for (var i = 0; i < from.length; i++) {
    t[from.codeUnitAt(i) - 0xE0] = to.codeUnitAt(i);
  }
  return t;
}();

/// Lowercase without accents, for matching.
String fold(String? s) {
  if (s == null) return '';
  final lower = s.toLowerCase();
  // runs over every title and description: a text with no accent is returned without a copy
  var i = 0;
  while (i < lower.length) {
    final c = lower.codeUnitAt(i);
    if (c >= 0xE0 && c <= 0xFC && _accents[c - 0xE0] != 0) break;
    i++;
  }
  if (i == lower.length) return lower;
  final out = Uint16List(lower.length);
  for (var j = 0; j < out.length; j++) {
    final c = lower.codeUnitAt(j);
    out[j] = c >= 0xE0 && c <= 0xFC && _accents[c - 0xE0] != 0 ? _accents[c - 0xE0] : c;
  }
  return String.fromCharCodes(out);
}

const _entities = {'amp': '&', 'lt': '<', 'gt': '>', 'quot': '"', 'apos': "'", 'nbsp': ' '};

/// HTML to readable plain text: paragraphs and list items become lines.
String htmlToText(String? html) {
  if (html == null || html.isEmpty) return '';
  var s = html
      .replaceAll(RegExp(r'<(script|style)[\s\S]*?</\1>', caseSensitive: false), '')
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|div|li|h[1-6]|tr)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  s = s.replaceAllMapped(RegExp(r'&(#\d+|#x[0-9a-fA-F]+|\w+);'), (m) {
    final e = m[1]!;
    if (e.startsWith('#x') || e.startsWith('#X')) return String.fromCharCode(int.parse(e.substring(2), radix: 16));
    if (e.startsWith('#')) return String.fromCharCode(int.parse(e.substring(1)));
    return _entities[e.toLowerCase()] ?? m[0]!;
  });
  return s
      .replaceAll(RegExp(r'[ \t ]+'), ' ')
      .replaceAll(RegExp(r' *\n *'), '\n')
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}

/// "R$ 1.234,56" → 1234.56
double? brl(String? s) {
  final m = RegExp(r'R\$\s*([\d.]+(?:,\d{1,2})?)').firstMatch(s ?? '');
  return m == null ? null : double.parse(m[1]!.replaceAll('.', '').replaceAll(',', '.'));
}

/// What kind of ticket a sector name is: inteira, meia, idoso, solidario, pcd or outro.
String ticketKind(String name) {
  final n = fold(name);
  if (RegExp(r'solidari|social|\bkg\b|quilo|kilo|alimento|doacao').hasMatch(n)) return 'solidario';
  if (RegExp(r'idoso|60\+|senior|melhor idade').hasMatch(n)) return 'idoso';
  if (RegExp(r'\bpcd\b|deficien|cadeirante|acessivel').hasMatch(n)) return 'pcd';
  if (RegExp(r'meia|estudante|professor|jovem|50%').hasMatch(n)) return 'meia';
  if (RegExp(r'cortesia|convite').hasMatch(n)) return 'outro';
  return 'inteira';
}

/// The sector part of a ticket name: "Pista - Meia-entrada" → "Pista".
String sectorName(String name) {
  final cut = name.split(RegExp(r'\s+[-–|/]\s+|\s*\(')).first.trim();
  return cut.isEmpty ? name.trim() : cut;
}

final _openingRe = [
  RegExp(r'show de abertura(?: com| de| fica por conta d[aeo]s?)?\s*[:\-–]?\s*([^\n.;!]{2,60})', caseSensitive: false),
  RegExp(r'abertura(?: do show)?\s+(?:com|de|fica por conta d[aeo]s?|:)\s*([^\n.;!]{2,60})', caseSensitive: false),
  RegExp(r'(?:abrindo a noite|abre a noite|abre o show)\s*(?:com|:)?\s*([^\n.;!]{2,60})', caseSensitive: false),
];

/// The opening act, if the text names one (not "abertura da casa/dos portões").
String? openingAct(String? text) {
  for (final re in _openingRe) {
    for (final m in re.allMatches(text ?? '')) {
      final v = m[1]!.trim().replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'[,:\-–]+$'), '').trim();
      final f = fold(v);
      if (RegExp(r'^(da casa|dos portoes|das portas|dos port|da bilheteria|\d|as \d)').hasMatch(f) || RegExp(r'\d{1,2}h').hasMatch(f)) continue;
      if (f.split(' ').length > 8) continue;
      return v;
    }
  }
  return null;
}

double _round(double v) => (v * 100).round() / 100;

/// Discounts and access from the ticket list and the description.
({Offer? meia, Offer? idoso, Offer? solidario, Offer? pcd}) discounts(String text, List<Ticket> tickets) {
  final t = fold(text);
  double? cheapest(String kind) {
    final ps = [for (final k in tickets) if (k.price != null && ticketKind(k.name) == kind) k.price!];
    return ps.isEmpty ? null : ps.reduce((a, b) => a < b ? a : b);
  }

  final full = cheapest('inteira');
  final half = full != null ? _round(full / 2) : null;

  final meiaPrice = cheapest('meia');
  final meiaText = RegExp(r'meia[- ]entrada|50% de desconto').hasMatch(t);
  final meia = meiaPrice != null || meiaText ? Offer(price: meiaPrice ?? half) : null;

  final idosoPrice = cheapest('idoso');
  final idosoText = RegExp(r'idos[oa]s?|60 anos|superior a 60|acima de 60').hasMatch(t);
  final idoso = idosoPrice != null || idosoText ? Offer(price: idosoPrice ?? meia?.price ?? half) : null;

  final kg = RegExp(r'(\d+(?:[.,]\d+)?)\s*(?:kg|quilos?|kilos?)\s*(?:de\s*)?(?:alimentos?|ra[cç][aã]o)').firstMatch(t);
  final solidarioText = kg != null || RegExp(r'alimento nao perecivel|ingresso solidario|meia solidaria|ingresso social').hasMatch(t);
  final solidarioPrice = cheapest('solidario');
  final solidario = solidarioPrice != null || solidarioText
      ? Offer(price: solidarioPrice, note: kg != null ? '+ ${kg[1]!.replaceAll('.', ',')} kg de alimento não perecível' : 'com doação de alimento')
      : null;

  final pcdTicket = tickets.any((k) => ticketKind(k.name) == 'pcd');
  final pcdText = RegExp(r'\bpcd\b|pessoas? com deficiencia|cadeirantes?|acessibilidade|acessivel|libras|mobilidade reduzida').hasMatch(t);
  final pcd = pcdTicket || pcdText ? Offer(price: cheapest('pcd')) : null;

  return (meia: meia, idoso: idoso, solidario: solidario, pcd: pcd);
}

/// What a ticket name says after its sector that changes who pays it or when: an age, an hour, a price.
final _condition = RegExp(r'r\$|\d+ anos\b|crianca|\bate\b|\bapos\b|valido');

/// Sectors: one row per sector with full and half price when both exist. Tickets of one sector with
/// different prices are batches (the cheapest counts), unless their names say who or when each is
/// for: "Ceia (crianças de 0 a 7 anos)", free, is not the price of "Ceia (acima de 13 anos)".
List<Sector> sectors(List<Ticket> tickets) {
  final rows = <String, Sector>{};
  final split = {
    for (final t in tickets)
      if (sectorName(t.name) != t.name.trim() && _condition.hasMatch(fold(t.name))) sectorName(t.name),
  };
  for (final t in tickets) {
    if (t.price == null) continue;
    final kind = ticketKind(t.name);
    if (kind == 'outro') continue;
    final sector = sectorName(t.name);
    final name = kind == 'inteira' && split.contains(sector) ? t.name.trim() : sector;
    final row = rows.putIfAbsent(name, () => Sector(name));
    if (kind == 'inteira') {
      row.inteira = row.inteira == null ? t.price : (t.price! < row.inteira! ? t.price : row.inteira);
    } else if (kind == 'meia') {
      row.meia = row.meia == null ? t.price : (t.price! < row.meia! ? t.price : row.meia);
    } else {
      row.outros.add((kind, t.name, t.price!));
    }
  }
  final list = rows.values.toList();
  list.sort((a, b) => (a.inteira ?? a.meia ?? 1e9).compareTo(b.inteira ?? b.meia ?? 1e9));
  return list;
}

final _categoryWords = <(String, RegExp)>[
  ('futebol', RegExp(r'futebol|x gremio|gremio x|x inter\b|inter x|gre-nal|grenal|brasileirao|libertadores')),
  ('comedia', RegExp(r'stand[- ]?up|comedia|humor|humorista|comediante|risada|improviso')),
  ('circo', RegExp(r'circo|circus|circense|cirque|palhaco')),
  ('infantil', RegExp(r'infantil|kids|crianca|turma da|patrulha canina|galinha pintadinha|mundo bita')),
  ('teatro', RegExp(r'teatro|espetaculo|musical|\bpecas?\b|ballet|\bbale\b|danca|\bopera')),
  ('festa', RegExp(r'festa|reveillon|balada|\bdj\b|rave|baile|carnaval|bloco')),
  ('show', RegExp(r'show|turne|tour|ao vivo|acustico|orquestra|sinfonica|banda|cantor|cantora|festival|concerto|tributo|cover')),
];

/// One category from a site category and the title.
String category(String? siteCategory, String title) {
  final sc = fold(siteCategory);
  final t = fold(title);
  if (RegExp(r'stand-up|humor|comedia').hasMatch(sc)) return 'comedia';
  if (sc.contains('infantil')) return 'infantil';
  if (RegExp(r'teatro|espetaculo|danca').hasMatch(sc)) return 'teatro';
  if (sc.contains('esporte') && t.contains('futebol')) return 'futebol';
  for (final (c, re) in _categoryWords) {
    if (re.hasMatch(t)) return c;
  }
  if (RegExp(r'show|musica|festa').hasMatch(sc)) return sc.contains('festa') && !t.contains('show') ? 'festa' : 'show';
  if (sc.contains('esporte')) return 'esporte';
  if (sc.contains('gastronomia')) return 'gastronomia';
  return 'outros';
}

/// Courses, talks, religion, business: not a night out.
bool unwanted(String? siteCategory, String title) {
  final sc = fold(siteCategory);
  final t = fold(title);
  return RegExp(r'curso|workshop|congresso|palestra|seminario|religi|empreendedor|negocios|saude|tecnologia|educacao|online').hasMatch(sc) ||
      RegExp(r'\bcurso\b|workshop|palestra|congresso|seminario|imersao|mentoria|treinamento|capacitacao|webinar|retiro').hasMatch(t);
}

final _noise = RegExp(
    r"\b(show|shows|turne|tour|ao vivo|acustico|apresenta|convida|em porto alegre|porto alegre|poa|rs|ingressos?|novo|nova|especial|edicao|pre[- ]venda|lote|20\d\d|celebra|comemora|\d+ anos)\b");

/// Who performs, guessed from the title: "Skank - Turnê de Despedida | Porto Alegre" → ["Skank"].
List<String> performers(String title) {
  final head = title.split(RegExp(r'\s+[-–—|:•]\s+|\s*[|:•]\s*|\s+-\s*|,\s*(?=\d)')).first;
  final parts = head.split(RegExp(r'\s+(?:e|&|\+|x|vs\.?|feat\.?|ft\.?|com|part\.?)\s+|\s*\+\s*|\s*/\s*', caseSensitive: false));
  final out = <String>[];
  for (final p in [head, ...parts]) {
    final v = p.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ').replaceAll(RegExp(r'[“”"«»]'), '').replaceAll(RegExp(r'\s+'), ' ').trim();
    final f = fold(v).replaceAll(RegExp('\\b(em |de )?${RegExp.escape(fold(place.name))}\\b'), ' ').replaceAll(_noise, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (f.length < 3 || RegExp(r'^\d+$').hasMatch(f)) continue;
    final words = v.split(' ').where((w) {
      final fw = fold(w).replaceAll(RegExp(r"[^a-z0-9' ]"), '');
      return fw.replaceAll("'", '').isNotEmpty && f.contains(fw);
    });
    final name = words.join(' ').trim();
    if (name.length >= 3 && !out.any((o) => fold(o) == fold(name))) out.add(name);
  }
  return out.take(4).toList();
}

/// Other acts of the bill, named after the title's first part ("SUMMER REGGAE | THE WAILERS + PATO
/// BANTON"). None in a tribute, which names who it is about.
List<String> alsoBilled(String title) {
  if (RegExp(r'tribut|cover|especial|interpret|tocando|\bcanta|homenag|celebra|sinf[oô]n|symphon|\bby\b', caseSensitive: false).hasMatch(title)) return [];
  // only a part that lists names with a "+": others say what the show is about
  final rest = title.split(RegExp(r'\s+[-–—|:•]\s+|\s*[|:•]\s*')).skip(1).where((p) => p.contains('+'));
  return [
    for (final part in rest)
      for (final p in part.split(RegExp(r'\s*[+&/]\s*|\s+e\s+', caseSensitive: false)))
        if (p.trim().contains(' ') && p.trim().length >= 6 && !RegExp(r'\d').hasMatch(p)) p.trim(),
  ].take(3).toList();
}

const _loose = {'a': '[aáàâã]', 'e': '[eéê]', 'i': '[ií]', 'o': '[oóôõ]', 'u': '[uúü]', 'c': '[cç]'};

/// The city's name as a pattern that takes it with or without accents, in any case.
String _cityPattern() => [
      for (final ch in fold(place.name).split('')) _loose[ch] ?? RegExp.escape(ch),
    ].join();

/// A title without what the card already says: the city ("- Curitiba (PR)", "em Curitiba"), the
/// date ("- 17/04/2027") and sale notes ("- Venda Geral"). "Kid Abelha - Curitiba - 17/04/2027 -
/// Venda Geral" → "Kid Abelha".
String cleanTitle(String title) {
  final city = _cityPattern();
  final uf = place.uf;
  final tail = [
    RegExp('\\s*\\(\\s*$city(\\s*[-–/,]\\s*$uf)?\\s*\\)\\s*\$', caseSensitive: false),
    RegExp('(\\s*[-–|•:]\\s*|\\s+em\\s+)$city(\\s*[-–/,]?\\s*\\(?$uf\\)?)?\\s*\$', caseSensitive: false),
    RegExp('\\s+$city\\s*[-–/,]\\s*\\(?$uf\\)?\\s*\$', caseSensitive: false),
    RegExp(r'\s*[-–|•]\s*\d{1,2}[/.]\d{1,2}([/.]\d{2,4})?\s*$'),
    RegExp(r'\s*[-–|•]\s*(venda geral|pr[eé][- ]?venda|[uú]ltimos ingressos|ingressos)\s*$', caseSensitive: false),
  ];
  var t = title.trim();
  for (var changed = true; changed;) {
    changed = false;
    for (final re in tail) {
      final next = t.replaceFirst(re, '').trim();
      if (next != t && next.length >= 3) {
        t = next;
        changed = true;
      }
    }
  }
  return t;
}

