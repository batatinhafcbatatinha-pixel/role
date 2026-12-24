// Which event pages were already read, so a daily refresh does not download them all again. Most of
// what a site lists is known from the day before, and a good part is in another city (Ticketmaster
// and Clube list the whole country or state): those pages say the same thing for days.
import 'event.dart';
import 'net.dart';

class PageMemory {
  PageMemory([Map<String, Map<String, Object?>>? kept]) : _kept = kept ?? {};

  /// url → when it was read, the ids of the events it gave, and when the first of them starts.
  final Map<String, Map<String, Object?>> _kept;

  /// A page with an event of the city is read again after this (prices, sold out)…
  static const eventAge = Duration(days: 3);
  /// …or on every refresh when the event is this close…
  static const soon = Duration(days: 7);
  /// …and one with nothing for the city, after this.
  static const emptyAge = Duration(days: 7);

  void clear() => _kept.clear();
  Map<String, Object?> toJson() => _kept;

  static PageMemory fromJson(Object? j) => PageMemory({
        for (final e in (j is Map ? j : const {}).entries) '${e.key}': Map<String, Object?>.from(e.value as Map),
      });

  List<String>? idsOf(String url) => (_kept[url]?['ids'] as List?)?.cast<String>();

  /// The ids the page gave, when it need not be read again yet; null when it must be.
  List<String>? fresh(String url, bool Function(String id) known, [DateTime? now]) {
    final k = _kept[url];
    final ids = idsOf(url);
    if (k == null || ids == null) return null;
    final t = now ?? DateTime.now();
    final age = t.difference(DateTime.fromMillisecondsSinceEpoch(k['at'] as int));
    if (ids.isEmpty) return age < emptyAge ? ids : null;
    final start = DateTime.fromMillisecondsSinceEpoch(k['start'] as int);
    if (age >= eventAge || start.difference(t) < soon || !ids.every(known)) return null;
    return ids;
  }

  void read(String url, List<Event> events, [DateTime? now]) {
    _kept[url] = {
      'at': (now ?? DateTime.now()).millisecondsSinceEpoch,
      'ids': [for (final e in events) e.id],
      if (events.isNotEmpty) 'start': events.map((e) => e.start.millisecondsSinceEpoch).reduce((a, b) => a < b ? a : b),
    };
  }

  /// Forgets the pages not read for a month: their events are long gone.
  void prune([DateTime? now]) {
    final since = (now ?? DateTime.now()).subtract(const Duration(days: 30)).millisecondsSinceEpoch;
    _kept.removeWhere((_, k) => (k['at'] as int) < since);
  }
}

/// Reads a site's event pages, four events at a time, skipping the ones read lately. The events of a
/// skipped page, and of one that did not answer, stay as they are ([Net.kept]).
Stream<List<Event>> readPages(Net net, Iterable<String> urls, List<Event> Function(String html, String url) parse) async* {
  var batch = <Event>[];
  for (final u in urls) {
    final ids = net.pages.fresh(u, net.known);
    if (ids != null) {
      net.kept.addAll(ids);
      continue;
    }
    final String? html;
    try {
      html = await net.text(u);
    } catch (_) {
      net.kept.addAll(net.pages.idsOf(u) ?? const []);
      continue;
    }
    if (html == null) continue; // gone (404)
    final found = parse(html, u);
    net.pages.read(u, found);
    batch.addAll(found);
    if (batch.length >= 4) {
      yield batch;
      batch = [];
    }
  }
  if (batch.isNotEmpty) yield batch;
}
