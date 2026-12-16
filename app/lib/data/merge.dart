// One card per real event: the same show listed by two sites becomes one event with both sites
// to buy from.
import 'event.dart';
import 'parse.dart';
import 'place.dart';

const _stop = {'de', 'da', 'do', 'das', 'dos', 'e', 'em', 'a', 'o', 'as', 'os', 'com', 'no', 'na', 'show', 'turne', 'tour', 'porto', 'alegre', 'rs', 'ao', 'vivo', 'the', 'ingresso', 'ingressos'};

Set<String> tokens(String title) => fold(title)
    .replaceAll(RegExp(r'[^a-z0-9 ]+'), ' ')
    .split(' ')
    .where((w) => w.length > 1 && !_stop.contains(w) && !RegExp(r'^\d+$').hasMatch(w))
    .toSet();

/// Day of the event in the city's time.
String localDay(DateTime d) => d.toUtc().add(Duration(hours: place.offset)).toIso8601String().substring(0, 10);

bool sameEvent(Event a, Event b) {
  if (localDay(a.start) != localDay(b.start)) return false;
  if (a.performers.isNotEmpty && b.performers.isNotEmpty) {
    final pa = fold(a.performers.first);
    if (pa.length > 3 && pa == fold(b.performers.first)) return true;
  }
  final ta = tokens(a.title);
  final tb = tokens(b.title);
  if (ta.isEmpty || tb.isEmpty) return false;
  final common = ta.where(tb.contains).length;
  return common / (ta.length < tb.length ? ta.length : tb.length) >= 0.6;
}

double _richness(Event e) => e.tickets.length * 10 + (e.venue.located ? 5 : 0) + (e.description.length.clamp(0, 3000)) / 300;

/// Merges duplicates, keeping the richest copy and every site that sells it.
/// Only events compared on the same day; the given events are left untouched (a merged card is a copy).
List<Event> dedupe(List<Event> events) {
  final sorted = [...events]..sort((a, b) => _richness(b).compareTo(_richness(a)));
  final out = <Event>[];
  final byDay = <String, List<int>>{};
  final copied = <int>{};
  for (final e in sorted) {
    final day = byDay.putIfAbsent(localDay(e.start), () => []);
    final at = day.where((i) => sameEvent(out[i], e)).firstOrNull;
    if (at == null) {
      day.add(out.length);
      out.add(e);
      continue;
    }
    if (copied.add(at)) out[at] = Event.fromJson(out[at].toJson());
    final twin = out[at];
    for (final s in e.sources) {
      if (!twin.sources.any((t) => t.url == s.url || t.site == s.site)) twin.sources.add(s);
    }
    twin.image ??= e.image;
    if (!twin.timeKnown && e.timeKnown) {
      twin
        ..start = e.start
        ..timeKnown = true;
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
