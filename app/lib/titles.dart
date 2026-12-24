// How a title reads in the app. Organizers write them as posters ("BOTA UM FUNK // 25.12 - SEXTA //
// Cabaret Poa"): the card already gives the day and the place, and capitals shout in a list. The
// event keeps the site's own title; only what is shown changes.
import 'data/event.dart';
import 'data/parse.dart' show fold, ticketKind;
import 'data/place.dart';

const _months = r'(?:jan(?:eiro)?|fev(?:ereiro)?|mar(?:[cç]o)?|abr(?:il)?|mai(?:o)?|jun(?:ho)?|jul(?:ho)?|ago(?:sto)?|set(?:embro)?|out(?:ubro)?|nov(?:embro)?|dez(?:embro)?)';
const _weekday = r'(?:segunda|ter[cç]a|quarta|quinta|sexta|s[aá]bado|domingo)(?:-feira)?';
const _date = '(?:(?:0?[1-9]|[12]\\d|3[01])[/.](?:0[1-9]|1[0-2])(?:[/.]\\d{2,4})?|\\d{1,2}(?:/|\\s+(?:de\\s+)?)$_months(?:\\s+(?:de\\s+)?20\\d\\d)?)';
const _time = r'(?:(?:[aà]s?\s+|a partir d[ae]s?\s+)?\d{1,2}(?:h(?:\d{2})?|:\d{2}h?))';

/// A piece that is only a day, a date, an hour, a year, or a few of them.
final _whenOnly = RegExp('^(?:(?:$_weekday|$_date|$_time|20[2-9]\\d)[\\s,–-]*)+\$', caseSensitive: false);

/// A date closing a piece: "BLUE SUMMER SESSIONS 26/12", "drinks (12/janeiro)", "Barco em 30.01.2027".
final _dateTail = RegExp('(?:\\s+em)?\\s+\\(?(?:$_weekday\\s+)?$_date\\)?\\s*(?:a partir d[ae]s?\\s+\\d{1,2}h)?\$', caseSensitive: false);

final _breaks = RegExp(r'\s*(?://|\\\\|::|\|)\s*|\s+>\s+|\s+/\s+|\s+[-–—]\s+');
final _pictures = RegExp(r'[\u{1F000}-\u{1FAFF}\u{2600}-\u{27BF}\u{FE0F}*]', unicode: true);

final _copy = RegExp(r'\s*\(c[oó]pia\)', caseSensitive: false);
final _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
/// A full stop closing a title, not an abbreviation's ("Jr.").
final _period = RegExp(r'(?<=\p{L}{4})\.\s*$', unicode: true);
final _spaces = RegExp(r'\s+');
final _notPlain = RegExp(r'[^a-z0-9]');

String _squeeze(String s) => fold(s).replaceAll(_notPlain, '');

/// The title without the day, the place and the poster's punctuation, in ordinary capitals.
String readableTitle(String title, {String? venue}) {
  final text = title.replaceAll(_pictures, '').replaceAll(_copy, '').trim();
  final where = _squeeze(venue ?? '');
  final city = _squeeze(place.name);

  bool isPlace(String piece) {
    final s = _squeeze(piece);
    if (s.isEmpty) return true;
    if (s == city) return true;
    return s.length >= 4 && where.length >= 4 && (where.startsWith(s) || s.startsWith(where));
  }

  final kept = StringBuffer();
  void add(String piece, String sep) {
    if (_whenOnly.hasMatch(piece) || !_letterOrDigit.hasMatch(piece)) return;
    final cut = piece.replaceFirst(_dateTail, '').trim();
    final p = calmCaps(cut.length >= 3 ? cut : piece);
    if (kept.isEmpty) {
      kept.write(p);
    } else if (!isPlace(p)) {
      kept.write('$sep$p');
    }
  }

  var at = 0;
  var sep = '';
  for (final m in _breaks.allMatches(text)) {
    add(text.substring(at, m.start).trim(), sep);
    // bars, slashes and long dashes all become the plain one
    sep = ' - ';
    at = m.end;
  }
  add(text.substring(at).trim(), sep);
  final out = kept.toString().replaceAll(_spaces, ' ').replaceAll(' ,', ',').replaceFirst(_period, '').trim();
  return out.length >= 2 ? out : calmCaps(title.trim());
}

const _acronyms = {
  'dj', 'mc', 'mcs', 'poa', 'rs', 'sc', 'sp', 'rj', 'vip', 'pcd', 'tv', 'ufrgs', 'pucrs', 'ufcspa', 'usp', 'fbc', 'eptc', 'ia', 'ti', 'ie', 'wav', 'cbme', 'amrigs', 'ciee', //
  'ac', 'dc', 'mpb', 'edm', 'uk', 'usa', 'eua', 'br', 'cd', 'lp', 'dvd', 'mtv', 'hq', 'rpg', 'pwa', 'inxs', 'abba', 'gnr', 'ccmq', 'secops',
};
const _roman = {'ii', 'iii', 'iv', 'vi', 'vii', 'viii', 'ix', 'xi', 'xii', 'xiii', 'xiv', 'xv', 'xx', 'xxi'};
const _small = {
  'a', 'o', 'as', 'os', 'e', 'é', 'de', 'da', 'do', 'das', 'dos', 'em', 'no', 'na', 'nos', 'nas', 'com', 'para', 'por', 'pra', 'que', //
  'ao', 'à', 'aos', 'às', 'um', 'uma', 'até', 'ate', 'após', 'sem', 'ou', 'the', 'of', 'and', 'by', 'to', 'in', 'on', 'ed', 'y', 'anos',
};

/// No vowels, yet not initials.
const _short = {'jr', 'sr', 'dr'};

final _dotted = RegExp(r'^(?:\p{L}\.)+\p{L}?$', unicode: true);
final _digitFirst = RegExp(r'^\d');
final _digit = RegExp(r'\d');
final _vowel = RegExp(r'[aeiouy]');
final _opening = RegExp(r'[–—:(\[!?."“-]$');
final _ending = RegExp(r'^\s*(?:$|-\s)');
/// A ticket's name: as a title, with the organizer's stray spaces and underscores gone.
String ticketName(String s) => calmCaps(s.replaceAll('_', ' ').replaceAll(_spaces, ' ').replaceAll(' )', ')').trim());

final _word = RegExp(r"[\p{L}\p{N}]+(?:['’.][\p{L}\p{N}]+)*", unicode: true);
final _letters = RegExp(r'\p{L}', unicode: true);

/// Capitals only where a sentence has them. A text mostly in capitals is rewritten word by word; in
/// one that mixes, only its longer shouted words are (a short one may be a name: GNR, EPTC).
String calmCaps(String s) {
  final letters = _letters.allMatches(s).map((m) => m[0]!).toList();
  if (letters.isEmpty) return s;
  final upper = letters.where((c) => c != c.toLowerCase()).length;
  final shouting = upper / letters.length > 0.6;
  return s.replaceAllMapped(_word, (m) {
    final w = m[0]!;
    if (w != w.toUpperCase() || w == w.toLowerCase()) return w;
    final low = w.toLowerCase();
    if (_acronyms.contains(low) || _roman.contains(low)) return w;
    if (_dotted.hasMatch(w)) return w; // C.U.N.T
    if (_digitFirst.hasMatch(w)) return low; // 01H30, 80S, 25TH
    if (_digit.hasMatch(w)) return w; // KAF3R
    final n = _letters.allMatches(w).length;
    if (!shouting && n < 5 && !_besideShout(s, m.start, m.end)) return w;
    // the start of the text, and of what follows a dash, colon or bracket
    final before = s.substring(0, m.start).trimRight();
    final opens = before.isEmpty || _opening.hasMatch(before);
    final ends = _ending.hasMatch(s.substring(m.end)); // "Lado A"
    if (ends && low == 'a') return w;
    if (_small.contains(low)) return opens ? '${low[0].toUpperCase()}${low.substring(1)}' : low;
    if (!_short.contains(low) && !_vowel.hasMatch(fold(w))) return w; // CPM, NX
    return '${low[0].toUpperCase()}${low.substring(1)}';
  });
}

/// The word before or after is a long one in capitals: "CORTIS DAY".
bool _besideShout(String s, int start, int end) {
  bool long(String? w) => w != null && _letters.allMatches(w).length >= 5 && w == w.toUpperCase();
  final before = _word.allMatches(s.substring(0, start)).lastOrNull?[0];
  return long(before) || long(_word.firstMatch(s.substring(end))?[0]);
}

final _said = RegExp(r'\bfree\b|gratis|gratuit|isent');
final _notForAll = RegExp(r'crianca|\banos\b|bolsa|\btrans\b|hospede|consumive|acompanhante');

/// Titles already worked out: a list asks for them again each time it is drawn.
final _shown = <String, String>{};

extension Shown on Event {
  /// The title the screens show.
  String get shownTitle => category == 'futebol' ? title : _shown['$title\n${venue.name}'] ??= readableTitle(title, venue: venue.name);

  /// A paid event that also has a free ticket anyone can take ("FREE até as 20h"). One for small
  /// children, a scholarship, or a zero the organizer left without a word does not count.
  bool get freeToo =>
      !isFree &&
      (priceFrom ?? 0) > 0 &&
      tickets.any((t) {
        if (t.price != 0 || ticketKind(t.name) != 'inteira') return false;
        final n = fold(t.name);
        return !_notForAll.hasMatch(n) && (_said.hasMatch(n) || (n.startsWith('ingresso') && !n.contains(r'r$')));
      });
}
