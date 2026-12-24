// Everything the app keeps on the phone, in one JSON file: the events, the fame and venue caches,
// the events the person saved, and the settings. No account, nothing leaves the phone.
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';

import 'event.dart';
import 'pages.dart';

class Store {
  Store._(this._file);
  final File? _file;

  List<Event> events = [];
  Map<String, Map<String, Object?>> fame = {};
  Map<String, List<dynamic>?> venues = {};
  /// Saved by the person: event id, the event as it was, and when.
  List<Map<String, Object?>> saved = [];
  Map<String, Object?> settings = {};
  /// Event pages already read, and what the cinema tab keeps (the city's id, each film's days).
  PageMemory pages = PageMemory();
  Map<String, Object?> cinema = {};
  DateTime? updatedAt;

  /// An in-memory store, for tests.
  factory Store.memory() => Store._(null);

  static Future<Store> open() async {
    final dir = await getApplicationSupportDirectory();
    return openFile(File('${dir.path}/role.json'));
  }

  /// The store kept in [file] (tests use a temporary one).
  static Future<Store> openFile(File file) async {
    final s = Store._(file);
    await s._load();
    return s;
  }

  Future<void> _load() async {
    final f = _file;
    if (f == null || !await f.exists()) return;
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      events = [for (final e in (j['events'] as List? ?? [])) Event.fromJson(Map<String, dynamic>.from(e))];
      fame = {for (final e in (j['fame'] as Map? ?? {}).entries) e.key as String: Map<String, Object?>.from(e.value)};
      venues = {for (final e in (j['venues'] as Map? ?? {}).entries) e.key as String: e.value as List?};
      // "clicked" is what older versions kept (events the person tapped Buy on): they become saved
      saved = [for (final c in (j['saved'] as List? ?? j['clicked'] as List? ?? [])) Map<String, Object?>.from(c)];
      settings = Map<String, Object?>.from(j['settings'] ?? {});
      pages = PageMemory.fromJson(j['pages']);
      cinema = Map<String, Object?>.from(j['cinema'] ?? {});
      updatedAt = j['updatedAt'] != null ? DateTime.tryParse(j['updatedAt']) : null;
    } catch (_) {
      // a broken file starts over: everything here can be collected again
    }
  }

  Future<void>? _saving;
  bool _again = false;

  /// Writes the file (atomically); calls during a write are folded into one more write.
  Future<void> save() async {
    final f = _file;
    if (f == null) return;
    if (_saving != null) {
      _again = true;
      return _saving;
    }
    _saving = () async {
      do {
        _again = false;
        // a copy of the data goes to another isolate, which encodes and writes it: encoding a
        // few MB of events on the UI isolate held the screen still for tens of milliseconds or more
        await _write(f.path, events, fame, venues, saved, settings, pages.toJson(), cinema, updatedAt);
      } while (_again);
    }();
    try {
      await _saving;
    } finally {
      _saving = null;
    }
  }
}

/// Encodes and writes the store in a background isolate. A plain function, so the closure sent there
/// carries only the data (not the [Store] or anything else around it).
Future<void> _write(String path, List<Event> events, Map<String, Map<String, Object?>> fame, Map<String, List<dynamic>?> venues,
        List<Map<String, Object?>> saved, Map<String, Object?> settings, Map<String, Object?> pages, Map<String, Object?> cinema, DateTime? updatedAt) =>
    Isolate.run(() async {
      final body = jsonEncode({
        'events': [for (final e in events) e.toJson()],
        'fame': fame,
        'venues': venues,
        'saved': saved,
        'settings': settings,
        'pages': pages,
        'cinema': cinema,
        'updatedAt': updatedAt?.toIso8601String(),
      });
      final tmp = File('$path.tmp');
      await tmp.writeAsString(body, flush: true);
      await tmp.rename(path);
    });
