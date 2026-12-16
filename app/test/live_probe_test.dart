// ignore_for_file: avoid_print, prefer_collection_literals
// Live check against the real sites (not part of the normal suite): run with
//   flutter test test/live_probe_test.dart (with LIVE=1 in the environment; CITY="Curitiba/PR" for
//   another city)
// Prints, per site: events found, errors, requests, and a sample; then a full refresh's request log.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:role/data/cinema.dart';
import 'package:role/data/collector.dart';
import 'package:role/data/event.dart';
import 'package:role/data/net.dart';
import 'package:role/data/place.dart';
import 'package:role/data/store.dart';

final live = Platform.environment['LIVE'] == '1';

void main() {
  final city = Platform.environment['CITY']?.split('/');
  if (city != null && city.length == 2) place = City(city[0], city[1].toUpperCase(), 0, 0);

  test('cinema: films and today\'s sessions', () async {
    final c = Cinema(Net());
    final id = await c.cityId(place);
    print('\n==== CINEMA ${place.label}: Ingresso id $id ====');
    if (id == null) return;
    final films = await c.movies(id);
    print('${films.length} films: ${films.take(8).map((m) => m.title).join(' | ')}');
    var none = 0;
    for (final f in films) {
      if ((await c.days(id, f.id)).isEmpty) none++;
    }
    print('$none of them have no session in the city (hidden)');
    final film = films.firstWhere((f) => c.hasSessions(id, f.id) == true);
    final days = await c.days(id, film.id);
    final shows = await c.showings(id, film.id, days.first);
    print('${film.title}: ${days.length} days; ${days.first}: ${shows.length} cinemas, '
        '${shows.map((s) => s.byKind(DateTime.now()).values.expand((l) => l).length).fold(0, (a, b) => a + b)} sessions to come');
  }, skip: !live);

  test('every site answers and gives Porto Alegre events', () async {
    final report = <String>[];
    await Future.wait([
      for (final s in allSources)
        () async {
          final net = Net();
          final sw = Stopwatch()..start();
          final events = <Event>[];
          String? err;
          try {
            await for (final b in s.list(net)) {
              events.addAll(b);
            }
          } catch (e) {
            err = '$e';
          }
          final bad = net.log.where((h) => h.status == 0 || h.status >= 400).toList();
          final sample = events.take(3).map((e) => '    ${e.start.toLocal()} | ${e.title} | ${e.venue.name} | R\$${e.priceFrom} | img=${e.image != null}');
          report.add([
            '${s.name}: ${events.length} events, ${net.log.length} req, ${bad.length} bad, ${sw.elapsed.inSeconds}s${err != null ? '  ERROR: $err' : ''}',
            for (final h in bad.take(5)) '    BAD ${h.status} ${h.host}${h.path}',
            ...sample,
          ].join('\n'));
        }(),
    ]);
    print('\n==== SOURCES ====\n${report.join('\n')}');
  }, skip: !live, timeout: const Timeout(Duration(minutes: 15)));

  test('a full refresh (details, venues, fame)', () async {
    final store = Store.memory();
    final c = Collector(store);
    final sw = Stopwatch()..start();
    await c.refresh(() {});
    final v = c.visible();
    final byHost = <String, List<int>>{};
    for (final h in c.net.log) {
      (byHost[h.host] ??= []).add(h.status);
    }
    print('\n==== REFRESH ${sw.elapsed.inSeconds}s, ${c.net.log.length} requests ====');
    for (final e in byHost.entries) {
      final st = <int, int>{};
      for (final s in e.value) {
        st[s] = (st[s] ?? 0) + 1;
      }
      print('  ${e.key}: $st');
    }
    print('failures: ${c.failures}');
    print('stored ${store.events.length}, visible ${v.length}, detailed ${v.where((e) => e.detailed).length}, '
        'located ${v.where((e) => e.venue.located).length}, famous ${v.where((e) => e.famous).length}, '
        'no image ${v.where((e) => e.image == null).length}, no price ${v.where((e) => e.priceFrom == null).length}');
    final cats = <String, int>{};
    for (final e in v) {
      cats[e.category] = (cats[e.category] ?? 0) + 1;
    }
    print('categories: $cats');
    print('famous: ${[for (final e in v) if (e.famous) e.famousName].toSet()}');
    print('not located: ${[for (final e in v) if (!e.venue.located) e.venue.name].toSet()}');
  }, skip: !live, timeout: const Timeout(Duration(minutes: 30)));
}
