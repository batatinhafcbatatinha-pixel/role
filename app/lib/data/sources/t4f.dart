// Ticket for Fun: few, big events. The home and the category pages embed them in Next.js data
// (title, image, "Cidade, UF", venue name, every date); only the city's are kept. The category
// pages are named by ids ("/categorias/nBMr7EMxcV7BRnHP"), read from the home's links.
import 'dart:convert';

import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import '../place.dart';

const _base = 'https://www.ticketsforfun.com.br';

/// The category pages the home links to.
List<String> t4fCategories(String html) =>
    {for (final m in RegExp(r'"hrefAs":"(/categorias/[A-Za-z0-9_-]+)"').allMatches(html)) m[1]!}.toList();

Iterable<Map> _walk(Object? o) sync* {
  if (o is Map) {
    if (o['slug'] is String && o['location'] is String && o['allDates'] is List) yield o;
    for (final v in o.values) {
      yield* _walk(v);
    }
  } else if (o is List) {
    for (final v in o) {
      yield* _walk(v);
    }
  }
}

/// A page's embedded events → the city's events, one per date.
List<Event> t4fEvents(String html) {
  final m = RegExp(r'<script id="__NEXT_DATA__"[^>]*>(.*?)</script>', dotAll: true).firstMatch(html);
  if (m == null) return [];
  final out = <Event>[];
  for (final e in _walk(jsonDecode(m[1]!))) {
    if (!place.isNamed('${e['location']}'.split(',').first)) continue;
    final title = '${e['title'] ?? e['displayName']}'.replaceAll(RegExp(r'\s*[-–]\s*\d{4}\s*$'), '').trim();
    for (final d in {...(e['allDates'] as List).map((x) => '$x')}) {
      final start = DateTime.tryParse('${d.replaceFirst(' ', 'T')}${place.tz}');
      if (start == null) continue;
      out.add(Event(
        id: 't4f-${e['slug']}-${d.substring(0, 10)}',
        title: title,
        category: category(null, title),
        start: start,
        image: e['imageSrc'] as String?,
        venue: Venue(name: e['locationName'] as String?, city: place.name),
        performers: e['performer'] != null && e['performer'] != 'Sem artista' ? ['${e['performer']}'] : const [],
        soldOut: e['ticketsAvailable'] == false,
        sources: [Source('Ticket for Fun', '$_base/evento/${e['slug']}')],
        detailed: true,
      ));
    }
  }
  return out;
}

class T4f implements EventSource {
  @override
  String get name => 'Ticket for Fun';

  @override
  Stream<List<Event>> list(Net net) async* {
    final seen = <String>{};
    final home = await net.text('$_base/') ?? '';
    for (final p in ['/', ...t4fCategories(home)]) {
      final html = p == '/' ? home : await net.text('$_base$p').catchError((_) => null);
      final batch = [
        for (final e in t4fEvents(html ?? ''))
          if (seen.add(e.id) && !unwanted(null, e.title)) e,
      ];
      if (batch.isNotEmpty) yield batch;
    }
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
