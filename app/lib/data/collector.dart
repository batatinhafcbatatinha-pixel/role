// Gathers the events on the phone, in the background, while the person already sees the last ones:
// 1. every site's listing (fast: the cards), merged as each page arrives;
// 2. the details of events not seen before (sectors, venue, description);
// 3. coordinates of venues known only by name;
// 4. who is really famous, along with all of it: each event is looked up as soon as a site lists it.
// Everything is kept, so the next time only new events cost anything.
import 'dart:async';

import 'event.dart';
import 'fame.dart';
import 'geo.dart';
import 'merge.dart';
import 'net.dart';
import 'parse.dart';
import 'sources/bilheteria.dart';
import 'sources/clube.dart';
import 'sources/fastix.dart';
import 'sources/futebol.dart';
import 'sources/ingresse.dart';
import 'sources/source.dart';
import 'sources/sympla.dart';
import 'sources/t4f.dart';
import 'sources/ticket360.dart';
import 'sources/ticketmaster.dart';
import 'sources/uhuu.dart';
import 'store.dart';

final allSources = <EventSource>[Sympla(), Uhuu(), Clube(), Ingresse(), Ticketmaster(), Fastix(), Ticket360(), Bilheteria(), T4f(), Futebol()];

/// Big clubs: any of their matches is a famous event.
final _bigClubs = RegExp(
    r'gr[eê]mio|internacional|flamengo|fluminense|vasco|botafogo|corinthians|palmeiras|s[aã]o paulo|santos|cruzeiro|atl[eé]tico[- ]mg|atl[eé]tico mineiro|athletico|bahia|vit[oó]ria|sport|fortaleza|cear[aá]',
    caseSensitive: false);
/// Dinners and sports are not looked up; "outros" is, as big shows with an unclear title land there.
const _noFameLookup = {'gastronomia', 'esporte'};

/// Derived fields from what the site gave: performers, discounts, sectors, opening act, price.
void enrich(Event e) {
  if (e.category != 'futebol') e.title = cleanTitle(e.title);
  if (e.performers.isEmpty) e.performers = performers(e.title);
  final d = discounts([e.description, e.rules ?? ''].join('\n'), e.tickets);
  e
    ..meia = d.meia
    ..idoso = d.idoso
    ..solidario = d.solidario
    ..pcd = d.pcd
    ..sectors = sectors(e.tickets)
    ..opening = openingAct(e.description);
  final prices = [for (final t in e.tickets) if (t.price != null && t.price! > 0) t.price!];
  if (prices.isNotEmpty) e.priceFrom = prices.reduce((a, b) => a < b ? a : b);
  if (e.isFree) e.priceFrom = 0;
  if (e.category == 'futebol') {
    final big = e.performers.where(_bigClubs.hasMatch).firstOrNull;
    e.famous = big != null || (e.league != null && !regionalLeagues.contains(e.league));
    e.famousName = big;
    e.fameChecked = true;
  }
}

class Collector {
  Collector(this.store, {Net? net, List<EventSource>? sources})
      : net = net ?? Net(),
        sources = sources ?? allSources {
    fame = Fame(this.net, store);
    geo = Geo(this.net, store);
  }

  final Store store;
  final Net net;
  final List<EventSource> sources;
  late final Fame fame;
  late final Geo geo;

  bool running = false;
  bool _cancelled = false;
  Completer<void>? _done;

  /// At most this many events get their details per refresh, soonest first; the rest on the next
  /// refresh or when opened (a big city has thousands, and Sympla asks for one call a second).
  static const detailsPerRefresh = 200;

  /// Stops the running refresh (the city changed) and waits for it to let go.
  Future<void> cancel() async {
    if (!running) return;
    _cancelled = true;
    await _done?.future;
  }
  /// Sites that failed in the last run (name → error), shown in Settings.
  final failures = <String, String>{};

  /// The events to show: not over, one per real event. Something that began more than 60 days ago
  /// and still runs is a membership or a pass ("Associação na ATC-RS - Network 2026"), not a night out.
  List<Event> visible() {
    final since = DateTime.now().subtract(const Duration(days: 60));
    final live = [for (final e in store.events) if (!e.isOver && e.start.isAfter(since)) e];
    final out = dedupe(live)..sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  /// Runs a refresh, calling `changed` (at most a few times a second) whenever something new shows.
  Future<void> refresh(void Function() changed) async {
    if (running) return;
    running = true;
    _cancelled = false;
    final done = _done = Completer<void>();
    var dirty = false;
    final tick = Timer.periodic(const Duration(milliseconds: 600), (_) {
      if (dirty) {
        dirty = false;
        changed();
      }
    });
    void touch() => dirty = true;
    try {
      store.events.removeWhere((e) => e.isOver);
      // the fame rules changed since these were checked: ask again
      if (store.settings['fameVersion'] != Fame.version) {
        for (final e in store.events) {
          if (e.category == 'futebol') continue;
          e
            ..fameChecked = false
            ..famous = false
            ..famousName = null;
        }
        store.settings['fameVersion'] = Fame.version;
      }
      final byId = {for (final e in store.events) e.id: e};
      final seen = <String>{};
      final complete = <String>{};
      failures.clear();
      net
        ..pages = (store.pages..prune())
        ..known = byId.containsKey
        ..kept.clear();

      // 4 goes along with the listings, then settles the doubts during the details. What an event of
      // kind "outros" is may only be known by its details: those doubts wait for them.
      var listing = true;
      final fameSoon = () async {
        final tried = <String>{};
        while (listing && !_cancelled) {
          await _fameByFans(touch, (e) => tried.add(e.id));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        }
        await _fame(touch, (e) => e.category != 'outros');
      }();

      // 1. listings, all sites at once
      await Future.wait([
        for (final s in sources)
          () async {
            try {
              await for (final batch in s.list(net)) {
                if (_cancelled) return;
                for (final e in batch) {
                  seen.add(e.id);
                  final old = byId[e.id];
                  if (old == null) {
                    // online or cancelled, its details said last time: not asked again for a week
                    if (!e.detailed && net.pages.fresh(e.id, net.known)?.isEmpty == true) continue;
                    enrich(e);
                    byId[e.id] = e;
                    store.events.add(e);
                  } else if (!old.detailed) {
                    old
                      ..image = old.image ?? e.image
                      ..image2 = old.image2 ?? e.image2
                      ..title = old.category == 'futebol' ? e.title : cleanTitle(e.title)
                      ..start = e.start
                      ..priceFrom = e.priceFrom ?? old.priceFrom
                      ..soldOut = e.soldOut;
                  } else if (e.detailed) {
                    // the listing gives everything (no detail page): take the new version, keep the fame answer
                    enrich(e);
                    if (e.category != 'futebol') {
                      e
                        ..famous = old.famous
                        ..famousName = old.famousName
                        ..fameChecked = old.fameChecked;
                    }
                    store.events[store.events.indexOf(old)] = e;
                    byId[e.id] = e;
                  } else {
                    // kept from before: its title gets what cleaning there is now
                    if (old.category != 'futebol') old.title = cleanTitle(old.title);
                    old
                      ..sectors = sectors(old.tickets)
                      ..soldOut = e.soldOut
                      ..image ??= e.image;
                  }
                }
                touch();
              }
              complete.add(s.name);
            } catch (err) {
              failures[s.name] = '$err';
            }
          }(),
      ]);
      listing = false;
      if (_cancelled) {
        await fameSoon;
        return;
      }
      seen.addAll(net.kept); // on pages not read again this time
      // events a site no longer lists were cancelled or sold off: drop them (only for sites that answered)
      store.events.removeWhere((e) => !seen.contains(e.id) && complete.contains(_sourceOf(e)));
      if (complete.isNotEmpty) store.updatedAt = DateTime.now();
      touch();
      unawaited(store.save());

      // 2. details of new events, soonest first (a site that asks to wait leaves the rest for next time)
      final pending = ([for (final e in store.events) if (!e.detailed && !e.isOver) e]..sort((a, b) => a.start.compareTo(b.start))).take(detailsPerRefresh);
      final drop = <Event>{};
      await forEachLimit(pending, 3, (e) async {
        if (_cancelled) return;
        final src = sources.firstWhere((s) => s.name == _sourceOf(e), orElse: () => sources.first);
        final keep = await src.details(net, e);
        if (!keep) {
          drop.add(e);
          store.pages.read(e.id, []);
        } else {
          e.detailed = true;
          enrich(e);
        }
        touch();
      });
      store.events.removeWhere(drop.contains);
      if (_cancelled) {
        await fameSoon;
        return;
      }
      unawaited(store.save());

      // 3, and the rest of 4
      await Future.wait([
        () async {
          for (final e in [...store.events]) {
            if (_cancelled) return;
            if (!e.venue.located) await geo.locate(e.venue);
          }
          touch();
        }(),
        fameSoon.then((_) => _fame(touch, (_) => true)),
      ]);
      await store.save();
    } finally {
      tick.cancel();
      running = false;
      done.complete();
      if (!_cancelled) changed();
    }
  }

  /// The events whose fame is not settled, soonest first.
  List<Event> _fameLeft(bool Function(Event) which) =>
      [for (final e in store.events) if (!e.fameChecked && !e.isOver && !_noFameLookup.contains(e.category) && which(e)) e]
        ..sort((a, b) => a.start.compareTo(b.start));

  void _markFamous(Event e, String name, void Function() touch) {
    e
      ..famous = true
      ..famousName = name
      ..fameChecked = true;
    touch();
  }

  /// Marks who is famous by fans alone, a quick call or two each. The others stay to be settled.
  Future<void> _fameByFans(void Function() touch, bool Function(Event) which) => forEachLimit(_fameLeft(which), 4, (e) async {
        if (_cancelled) return;
        for (final p in [...e.performers.take(2), ...alsoBilled(e.title)]) {
          if (await fame.quick(p, category: e.category) != null) return _markFamous(e, p, touch);
        }
      });

  /// Settles who is famous among the events not looked up yet: by fans, then the doubts. When a site asks to wait, waits (up to two minutes, three times) instead of leaving the
  /// rest without an answer until the next day.
  Future<void> _fame(void Function() touch, bool Function(Event) which) async {
    await _fameByFans(touch, which);
    for (var round = 0; round < 3 && !_cancelled; round++) {
      final rest = _fameLeft(which);
      bool promising(Event e) => e.performers.take(2).any((p) => fame.promising(p, e.category));
      await forEachLimit([...rest.where(promising), ...rest.where((e) => !promising(e))], 3, (e) async {
        if (_cancelled) return;
        for (final p in e.performers.take(2)) {
          if (await fame.why(p, category: e.category) != null) return _markFamous(e, p, touch);
        }
        e.fameChecked = true;
      });
      final now = DateTime.now();
      final waits = [for (final t in net.cooling.values) if (t.isAfter(now)) t.difference(now)]..sort();
      if (_fameLeft(which).isEmpty || waits.isEmpty || waits.first > const Duration(minutes: 2)) return;
      for (final until = now.add(waits.first); !_cancelled && DateTime.now().isBefore(until);) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
    }
  }

  /// Details of one event right now (the person opened it before the background got to it).
  Future<Event?> detailsNow(String id) async {
    final e = store.events.where((x) => x.id == id).firstOrNull;
    if (e == null) return null;
    if (!e.detailed) {
      final src = sources.firstWhere((s) => s.name == _sourceOf(e), orElse: () => sources.first);
      if (await src.details(net, e)) {
        e.detailed = true;
        enrich(e);
        await geo.locate(e.venue);
        unawaited(store.save());
      }
    }
    return e;
  }

  String _sourceOf(Event e) => switch (e.id.split('-').first) {
        'sympla' || 'bileto' => 'Sympla',
        'uhuu' => 'Uhuu',
        'clube' => 'Clube do Ingresso',
        'ingresse' => 'Ingresse',
        'ticketmaster' => 'Ticketmaster',
        'fastix' => 'Fastix',
        'ticket360' => 'Ticket360',
        'bilheteria' => 'Bilheteria Digital',
        't4f' => 'Ticket for Fun',
        'futebol' => 'Futebol',
        final other => other,
      };
}
