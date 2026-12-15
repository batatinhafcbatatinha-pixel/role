// The app's state: the events (from the phone, refreshed in the background), the filters and
// order of the home, the person's location (only if they allow it), the theme and the events they
// clicked to buy.
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'data/collector.dart';
import 'data/event.dart';
import 'data/geo.dart';
import 'data/net.dart';
import 'data/parse.dart' show fold;
import 'data/store.dart';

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

/// Porto Alegre's center, for the map when the person does not share where they are.
const poaCenter = (lat: -30.0346, lng: -51.2177);

class AppState extends ChangeNotifier {
  AppState(this.store) : collector = Collector(store) {
    _events = collector.visible();
  }

  final Store store;
  final Collector collector;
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
        list.sort((a, b) => (a.priceFrom ?? double.infinity).compareTo(b.priceFrom ?? double.infinity));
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

  /// Refreshes only when the last one is older than [maxAge] (opening or coming back to the app).
  Future<void> refreshIfOld({Duration maxAge = const Duration(minutes: 30)}) async {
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

  // ---- clicked to buy

  List<Event> get clicked {
    final out = <Event>[];
    for (final c in store.clicked) {
      final id = c['id'] as String;
      final live = _events.where((e) => e.id == id || e.sources.any((s) => s.url == c['url'])).firstOrNull;
      final e = live ?? Event.fromJson(Map<String, dynamic>.from(c['event'] as Map));
      if (!e.isOver) out.add(e);
    }
    out.sort((a, b) => a.start.compareTo(b.start));
    return out;
  }

  bool wasClicked(Event e) => store.clicked.any((c) => c['id'] == e.id);

  void markClicked(Event e, Source s) {
    store.clicked.removeWhere((c) => c['id'] == e.id);
    store.clicked.add({'id': e.id, 'url': s.url, 'site': s.site, 'at': DateTime.now().toIso8601String(), 'event': e.toJson()});
    // events that are over leave the list for good
    store.clicked.removeWhere((c) {
      final ev = c['event'];
      return ev is Map && Event.fromJson(Map<String, dynamic>.from(ev)).isOver;
    });
    store.save();
    notifyListeners();
  }

  void forgetClicked(Event e) {
    store.clicked.removeWhere((c) => c['id'] == e.id);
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
