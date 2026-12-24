// Polite HTTP from the phone: a browser-like user agent, a pause between calls to the same host
// (one a second for Wikimedia and OpenStreetMap, as they ask; Sympla's event API blocks a fast
// client for minutes), retries with backoff. A host that answers 429 is left alone for the time
// it asks (Retry-After, or longer for a Cloudflare challenge): later calls to it fail at once.
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'pages.dart';

const browserUa = 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36';
/// Wikimedia limits clients that do not say who they are to about ten calls: name the app and a contact.
const appUa = 'RoleEventos/0.2 (https://github.com/batatinhafcbatatinha-pixel/role; agenda de eventos)';

/// One request, kept to show what the app asked of each site.
typedef NetHit = ({DateTime at, String method, String host, String path, int status, int ms, int bytes});

class Net {
  Net([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  /// Every request since the app opened (the last 2000).
  final log = <NetHit>[];

  /// The event pages already read, whether an event is still kept, and the ids of the events that
  /// stay without their page being read again. The collector sets them for each refresh.
  PageMemory pages = PageMemory();
  bool Function(String id) known = (_) => false;
  final kept = <String>{};

  /// Counts a picture's download with the other requests.
  void noteImage(Uri u, int status, int ms, int bytes) => _note('IMG', u, status, ms, bytes);

  void _note(String method, Uri u, int status, int ms, int bytes) {
    log.add((at: DateTime.now(), method: method, host: u.host, path: u.path, status: status, ms: ms, bytes: bytes));
    if (log.length > 2000) log.removeRange(0, log.length - 2000);
    // shows in `adb logcat -s flutter`
    print('ROLE_NET $method $status ${ms}ms ${bytes}B ${u.host}${u.path}');
  }
  final _next = <String, DateTime>{};
  /// Hosts that answered 429, and until when they are left alone.
  final cooling = <String, DateTime>{};

  String _key(Uri u) => u.host.replaceFirst(RegExp(r'^[a-z]{2}\.'), '');

  Duration _gap(String host) => switch (host) {
        _ when RegExp(r'wiki(pedia|media|data)\.org$|openstreetmap\.org$').hasMatch(host) => const Duration(milliseconds: 1100),
        'api.deezer.com' => const Duration(milliseconds: 130), // it takes 50 calls in 5 seconds
        'event-page.svc.sympla.com.br' => const Duration(milliseconds: 1200),
        _ => const Duration(milliseconds: 350),
      };

  /// Throws when the host asked to be left alone and the time is not up.
  void _checkCooling(Uri u) {
    final until = cooling[_key(u)];
    if (until != null && until.isAfter(DateTime.now())) throw Exception('HTTP 429 ${u.host}: aguardando até ${until.toIso8601String().substring(11, 19)}');
  }

  void _cool(Uri u, http.BaseResponse r) {
    final asked = int.tryParse(r.headers['retry-after'] ?? '');
    final wait = r.headers['cf-mitigated'] != null
        ? const Duration(minutes: 15)
        : Duration(seconds: (asked ?? 60).clamp(10, 1800));
    cooling[_key(u)] = DateTime.now().add(wait);
  }

  Future<void> _pace(Uri u) async {
    final host = _key(u);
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
      _checkCooling(u);
      await _pace(u);
      final sw = Stopwatch()..start();
      try {
        final r = await _client
            .get(u, headers: {'User-Agent': browserUa, 'Accept-Language': 'pt-BR,pt;q=0.9', ...headers})
            .timeout(const Duration(seconds: 20));
        _note('GET', u, r.statusCode, sw.elapsedMilliseconds, r.bodyBytes.length);
        if (r.statusCode == 404) return null;
        if (r.statusCode < 300) return utf8.decode(r.bodyBytes, allowMalformed: true);
        last = 'HTTP ${r.statusCode} $url';
        if (r.statusCode == 429) {
          _cool(u, r);
          break;
        }
        if (r.statusCode < 500) break;
      } catch (e) {
        _note('GET', u, 0, sw.elapsedMilliseconds, 0); // no answer: timeout or network error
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

  Future<http.Response> post(String url, {Map<String, String> headers = const {}, Object? body}) async {
    final u = Uri.parse(url);
    _checkCooling(u);
    await _pace(u);
    final sw = Stopwatch()..start();
    final r = await _client.post(u, headers: headers, body: body).timeout(const Duration(seconds: 20));
    _note('POST', u, r.statusCode, sw.elapsedMilliseconds, r.bodyBytes.length);
    if (r.statusCode == 429) _cool(u, r);
    return r;
  }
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
