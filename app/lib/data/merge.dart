// One card per real event: the same show listed by two sites becomes one event with both sites
// to buy from.
import 'event.dart';
import 'parse.dart';
import 'place.dart';

const _stop = {'de', 'da', 'do', 'das', 'dos', 'e', 'em', 'a', 'o', 'as', 'os', 'com', 'no', 'na', 'show', 'turne', 'tour', 'porto', 'alegre', 'rs', 'ao', 'vivo', 'the', 'ingresso', 'ingressos'};

final _nonWord = RegExp(r'[^a-z0-9 ]+');
final _digits = RegExp(r'^\d+$');

Set<String> tokens(String title) => fold(title)
    .replaceAll(_nonWord, ' ')
    .split(' ')
    .where((w) => w.length > 1 && !_stop.contains(w) && !_digits.hasMatch(w))
    .toSet();

/// Day of the event in the city's time.
String localDay(DateTime d) => d.toUtc().add(Duration(hours: place.offset)).toIso8601String().substring(0, 10);

/// What [sameEvent] compares, worked out once per event instead of once per pair.
class _Key {
  _Key(Event e)
      : day = localDay(e.start),
        performer = e.performers.isEmpty ? null : fold(e.performers.first),
        words = tokens(e.title),
        sites = {for (final s in e.sources) s.site},
        start = e.start,
        venue = fold(e.venue.name).trim();
  final String day;
  final String? performer;
  final Set<String> words;
  final Set<String> sites;
  final DateTime start;
  final String venue;

  bool same(_Key b) {
    if (day != b.day) return false;
    // one site lists an event once: two of its listings are two events (four restaurants' "Ceia de
    // Natal", the 10h and the 11h session), unless hour and place are the same too
    if (sites.any(b.sites.contains) && (start != b.start || venue != b.venue)) return false;
    final pa = performer;
    if (pa != null && b.performer != null && pa.length > 3 && pa == b.performer) return true;
    if (words.isEmpty || b.words.isEmpty) return false;
    final common = words.where(b.words.contains).length;
    return common / (words.length < b.words.length ? words.length : b.words.length) >= 0.6;
  }
}

bool sameEvent(Event a, Event b) => _Key(a).same(_Key(b));

double _richness(Event e) => e.tickets.length * 10 + (e.venue.located ? 5 : 0) + (e.description.length.clamp(0, 3000)) / 300;

/// Merges duplicates, keeping the richest copy and every site that sells it.
/// Only events compared on the same day; the given events are left untouched (a merged card is a copy).
List<Event> dedupe(List<Event> events) {
  final rich = {for (final e in events) e: _richness(e)};
  final sorted = [...events]..sort((a, b) => rich[b]!.compareTo(rich[a]!));
  final out = <Event>[];
  final keys = <_Key>[];
  final byDay = <String, List<int>>{};
  final copied = <int>{};
  for (final e in sorted) {
    final key = _Key(e);
    final day = byDay.putIfAbsent(key.day, () => []);
    final at = day.where((i) => keys[i].same(key)).firstOrNull;
    if (at == null) {
      day.add(out.length);
      out.add(e);
      keys.add(key);
      continue;
    }
    if (copied.add(at)) out[at] = Event.fromJson(out[at].toJson());
    final twin = out[at];
    for (final s in e.sources) {
      if (!twin.sources.any((t) => t.url == s.url || t.site == s.site)) twin.sources.add(s);
    }
    keys[at].sites.addAll(key.sites);
    twin.image ??= e.image;
    if (!twin.timeKnown && e.timeKnown) {
      twin
        ..start = e.start
        ..timeKnown = true;
      keys[at] = _Key(twin); // its day may have moved; its sites come along
    }
    if (twin.description.isEmpty && e.description.isNotEmpty) twin.description = e.description;
    if (!twin.venue.located && e.venue.located) twin.venue = Venue.fromJson(e.venue.toJson());
    if (twin.venue.name == null && e.venue.name != null) twin.venue.name = e.venue.name;
    if (twin.priceFrom == null || (e.priceFrom != null && e.priceFrom! < twin.priceFrom!)) twin.priceFrom = e.priceFrom ?? twin.priceFrom;
    final rules = [twin.rules, e.rules].whereType<String>().where((r) => r.isNotEmpty).toSet();
    twin.rules = rules.isEmpty ? null : rules.join('\n\n');
    twin.famous = twin.famous || e.famous;
    twin.famousName ??= e.famousName;
  }
  return out;
}
