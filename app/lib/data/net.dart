// Polite HTTP from the phone: a browser-like user agent, a pause between calls to the same host
// (one a second for Wikimedia and OpenStreetMap, as they ask), retries with backoff.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

const browserUa = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';
const appUa = 'RoleEventos/0.1 (agenda de eventos de Porto Alegre)';

class Net {
  Net([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;
  final _next = <String, DateTime>{};

  Duration _gap(String host) =>
      RegExp(r'wiki(pedia|media|data)\.org$|openstreetmap\.org$').hasMatch(host) ? const Duration(milliseconds: 1100) : const Duration(milliseconds: 350);

  Future<void> _pace(Uri u) async {
    final host = u.host.replaceFirst(RegExp(r'^[a-z]{2}\.'), '');
    final now = DateTime.now();
    final at = _next[host] ?? now;
    final start = at.isAfter(now) ? at : now;
    _next[host] = start.add(_gap(host));
    if (start.isAfter(now)) await Future.delayed(start.difference(now));
  }

  /// The body, or null on 404. Throws after the retries.
  Future<String?> text(String url, {Map<String, String> headers = const {}, int tries = 3}) async {
    final u = Uri.parse(url);
    Object? last;
    for (var i = 0; i < tries; i++) {
      await _pace(u);
      try {
        final r = await _client
            .get(u, headers: {'User-Agent': browserUa, 'Accept-Language': 'pt-BR,pt;q=0.9', ...headers})
            .timeout(const Duration(seconds: 20));
        if (r.statusCode == 404) return null;
        if (r.statusCode < 300) return utf8.decode(r.bodyBytes, allowMalformed: true);
        last = 'HTTP ${r.statusCode} $url';
        if (r.statusCode < 500 && r.statusCode != 429) break;
      } catch (e) {
        last = e;
      }
      await Future.delayed(Duration(milliseconds: 800 * (1 << i)));
    }
    throw Exception(last);
  }

  Future<dynamic> json(String url, {Map<String, String> headers = const {}, int tries = 3}) async {
    final body = await text(url, headers: {'Accept': 'application/json', ...headers}, tries: tries);
    return body == null ? null : jsonDecode(body);
  }

  Future<http.Response> post(String url, {Map<String, String> headers = const {}, Object? body}) =>
      _client.post(Uri.parse(url), headers: headers, body: body).timeout(const Duration(seconds: 20));
}

/// Runs `fn` over `items` with at most `n` at a time.
Future<void> forEachLimit<T>(Iterable<T> items, int n, Future<void> Function(T) fn) async {
  final it = items.iterator;
  Future<void> worker() async {
    while (true) {
      T item;
      if (!it.moveNext()) return;
      item = it.current;
      try {
        await fn(item);
      } catch (_) {}
    }
  }

  await Future.wait([for (var i = 0; i < n; i++) worker()]);
}
