// The app's state: the events (from the phone, refreshed in the background), the filters and
// order of the home, the city, the person's location (only if they allow it), the theme and the
// events they saved.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:geolocator/geolocator.dart';

import 'data/cinema.dart';
import 'data/collector.dart';
import 'data/event.dart';
import 'data/geo.dart';
import 'data/images.dart';
import 'data/net.dart';
import 'data/parse.dart' show fold;
import 'data/place.dart';
import 'data/store.dart';
import 'titles.dart';

enum SortBy { date, price, distance }

/// Kind names (Shows, Comédia…), so "comedia" finds stand-up. (`categories` is shadowed in Filters.)
const _kindNames = categories;

class Filters {
  final Set<String> categories = {};
  /// What was typed in the search, folded (no accents, lower case).
  String query = '';
  bool famous = false;
  bool pcd = false;
  bool idoso = false;
  bool meia = false;
  bool solidario = false;

  bool get any => categories.isNotEmpty || famous || pcd || idoso || meia || solidario || query.isNotEmpty;
  void clear() {
    query = '';
    categories.clear();
    famous = pcd = idoso = meia = solidario = false;
  }

  /// Every word typed has to be in the title, the venue or a performer.
  bool _matches(Event e) {
    if (query.isEmpty) return true;
    final hay = fold([e.title, e.venue.name ?? '', e.venue.address ?? '', ...e.performers, _kindNames[e.category] ?? ''].join(' '));
    return query.split(' ').every(hay.contains);
  }

  bool test(Event e) =>
      _matches(e) &&
      (categories.isEmpty || categories.contains(e.category)) &&
      (!famous || e.famous) &&
      (!pcd || e.pcd != null) &&
      (!idoso || e.idoso != null) &&
      (!meia || e.meia != null) &&
      (!solidario || e.solidario != null);
}

class AppState extends ChangeNotifier {
  AppState(this.store) : collector = Collector(store) {
    cinema = Cinema(collector.net, store);
    ImageFiles.onDownload = collector.net.noteImage;
    place = City.fromJson(store.settings['city']) ?? portoAlegre;
    _events = collector.visible();
  }

  final Store store;
  final Collector collector;
  late final Cinema cinema;
  List<Event> _events = [];
  final filters = Filters();
  SortBy sortBy = SortBy.date;
  Position? position;
  String? locationError;

  bool get refreshing => collector.running;
  DateTime? get updatedAt => store.updatedAt;
  Map<String, String> get failures => collector.failures;

  // ---- events

  /// Starts a background refresh; the screens update as events arrive.
  Future<void> refresh() => collector.refresh(() {
        _events = collector.visible();
        notifyListeners();
      });

  // the lists are built once per change, not on every frame that reads them
  List<Event>? _all, _visible;

  @override
  void notifyListeners() {
    _all = _visible = null;
    super.notifyListeners();
  }

  List<Event> get all => _all ??= _events.where((e) => !e.isOver).toList(growable: false);

  double? distanceTo(Event e) {
    final p = position;
    if (p == null || !e.venue.located) return null;
    return km(p.latitude, p.longitude, e.venue.lat!, e.venue.lng!);
  }

  /// The home list: filtered, then ordered.
  List<Event> get visible => _visible ??= _sorted();

  List<Event> _sorted() {
    final list = all.where(filters.test).toList();
    switch (sortBy) {
      case SortBy.date:
        list.sort((a, b) => a.start.compareTo(b.start));
      case SortBy.price:
        double cost(Event e) => e.freeToo ? 0 : e.priceFrom ?? double.infinity;
        list.sort((a, b) => cost(a).compareTo(cost(b)));
      case SortBy.distance:
        list.sort((a, b) => (distanceTo(a) ?? double.infinity).compareTo(distanceTo(b) ?? double.infinity));
    }
    return list;
  }

  void setSort(SortBy s) {
    sortBy = s;
    notifyListeners();
  }

  void changed() => notifyListeners();

  void search(String text) {
    final q = fold(text).replaceAll(RegExp(r'\s+'), ' ').trim();
    if (q == filters.query) return;
    filters.query = q;
    notifyListeners();
  }

  /// Requests made since the app opened.
  List<NetHit> get requests => collector.net.log;

  /// How old the events may get before opening the app reads the sites again. A day: new shows and
  /// sold-out ones show up by the next day, and the phone is spared some hundred requests each time
  /// the app is opened. Pulling the list down (or "Atualizar agora") reads them whenever wanted.
  static const autoRefreshAge = Duration(days: 1);

  /// Refreshes only when the last complete one is older than [maxAge] (opening or coming back to the
  /// app). One that was cut short (the app closed, the city changed) leaves the date as it was, so
  /// the next opening finishes it.
  Future<void> refreshIfOld({Duration maxAge = autoRefreshAge}) async {
    final last = updatedAt;
    if (last == null || DateTime.now().difference(last) > maxAge) await refresh();
  }

  /// The event with its details, fetching them now when the background has not yet.
  Future<Event> withDetails(Event e) async {
    if (e.detailed) return e;
    final full = await collector.detailsNow(e.id).catchError((_) => null);
    if (full == null || !full.detailed) return e;
    _events = collector.visible();
    notifyListeners();
    return _events.where((x) => x.id == e.id).firstOrNull ?? e;
  }

  // ---- city

  City get city => place;

  List<City>? _cities;

  /// Every Brazilian municipality (read once from the app's files).
  Future<List<City>> cities() async => _cities ??= parseCities(await rootBundle.loadString('assets/cidades.json'));

  /// Shows another city: what the phone kept of the old one goes, and its sites are read.
  Future<void> setCity(City c) async {
    if (c == place) return;
    await collector.cancel();
    place = c;
    store.settings['city'] = c.toJson();
    store.events.clear();
    store.pages.clear(); // what a page gave was for the other city
    store.updatedAt = null;
    _events = [];
    filters.clear();
    if (sortBy == SortBy.distance && position == null) sortBy = SortBy.date;
    await store.save();
    notifyListeners();
    unawaited(refresh());
  }

  /// The municipality where the person is, when location is on and known.
  Future<City?> cityHere() async {
    final p = position;
    if (p == null) return null;
    return nearestCity(await cities(), p.latitude, p.longitude);
  }

  // ---- settings

  ThemeMode get themeMode => switch (store.settings['theme']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };

  set themeMode(ThemeMode m) {
    store.settings['theme'] = switch (m) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    store.save();
    notifyListeners();
  }

  /// The lists as rows with a small picture, several to a screen, instead of large pictures.
  bool get compact => store.settings['compact'] == true;

  set compact(bool on) {
    store.settings['compact'] = on;
    store.save();
    notifyListeners();
  }

  bool get useLocation => store.settings['location'] == true;

  /// Turns location on (asking the phone's permission) or off.
  Future<void> setUseLocation(bool on) async {
    store.settings['location'] = on;
    if (!on) {
      position = null;
      if (sortBy == SortBy.distance) sortBy = SortBy.date;
    }
    store.save();
    notifyListeners();
    if (on) await locate(ask: true);
  }

  /// Reads where the person is, if they allowed it. `ask` shows the permission prompt.
  Future<void> locate({bool ask = false}) async {
    if (!useLocation) return;
    locationError = null;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        locationError = 'A localização do celular está desligada.';
        notifyListeners();
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied && ask) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        locationError = perm == LocationPermission.deniedForever
            ? 'Permissão negada. Libere a localização para o Rolê nos ajustes do celular.'
            : 'Permissão de localização negada.';
        notifyListeners();
        return;
      }
      position = await Geolocator.getLastKnownPosition() ?? await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium));
      notifyListeners();
      final fresh = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium));
      position = fresh;
      notifyListeners();
    } catch (e) {
      locationError = 'Não consegui ler a localização.';
      notifyListeners();
    }
  }

  // ---- saved

  /// Saved events still to come, soonest first (as kept, or as the sites now show them).
  List<Event> get saved {
    final out = <Event>[];
    for (final c in store.saved) {
      final id = c['id'] as String;
      final live = _events.where((e) => e.id == id).firstOrNull;
      final e = live ?? Event.fromJson(Map<String, dynamic>.from(c['event'] as Map));
      if (!e.isOver) out.add(e);
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  bool isSaved(Event e) => store.saved.any((c) => c['id'] == e.id);

  /// Saves the event, or forgets it when it was saved.
  void toggleSaved(Event e) {
    if (isSaved(e)) {
      store.saved.removeWhere((c) => c['id'] == e.id);
    } else {
      store.saved.add({'id': e.id, 'at': DateTime.now().toIso8601String(), 'event': e.toJson()});
    }
    // events that are over leave the list for good
    store.saved.removeWhere((c) {
      final ev = c['event'];
      return ev is Map && Event.fromJson(Map<String, dynamic>.from(ev)).isOver;
    });
    store.save();
    notifyListeners();
  }
}

/// Gives the state to every screen below it.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
  static AppState read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
