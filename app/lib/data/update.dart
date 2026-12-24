// The app updating itself from its GitHub releases: which one is the newest, and its APK downloaded.
// Android's own installer does the rest, and refuses an APK signed with another key.
import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;

const releasesUrl = 'https://github.com/batatinhafcbatatinha-pixel/role/releases';

/// Whether version [a] ("1.10.0") comes after [b] ("1.9.2").
bool newerVersion(String a, String b) {
  List<int> parts(String v) => [for (final x in v.split('+').first.split('.')) int.tryParse(x) ?? 0];
  final x = parts(a), y = parts(b);
  for (var i = 0; i < x.length || i < y.length; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d > 0;
  }
  return false;
}

class Updates {
  Updates([http.Client? client]) : _client = client ?? http.Client();
  final http.Client _client;

  /// The newest release's version. Read from where "latest" redirects to: GitHub's API allows only
  /// 60 calls an hour to everyone behind the same address, which on mobile data is a crowd.
  Future<String> latest() async {
    final r = await _client
        .send(http.Request('GET', Uri.parse('$releasesUrl/latest'))..followRedirects = false)
        .timeout(const Duration(seconds: 20));
    unawaited(r.stream.drain<void>().catchError((_) {}));
    final v = RegExp(r'/releases/tag/v(\d+(?:\.\d+)*)$').firstMatch(r.headers['location'] ?? '')?[1];
    if (v == null) throw HttpException('HTTP ${r.statusCode}: no release');
    return v;
  }

  static Uri apkUrl(String version) => Uri.parse('$releasesUrl/download/v$version/role-$version.apk');

  /// The APK of [version] saved in [dir], telling how much of it has come (0 to 1).
  Future<File> download(String version, Directory dir, void Function(double) onProgress) async {
    final r = await _client.send(http.Request('GET', apkUrl(version))).timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) {
      unawaited(r.stream.drain<void>().catchError((_) {}));
      throw HttpException('HTTP ${r.statusCode}');
    }
    await dir.create(recursive: true);
    final file = File('${dir.path}/role-$version.apk');
    final out = file.openWrite();
    final total = r.contentLength ?? 0;
    var got = 0;
    try {
      await for (final chunk in r.stream.timeout(const Duration(seconds: 30))) {
        out.add(chunk);
        got += chunk.length;
        if (total > 0) onProgress(got / total);
      }
    } finally {
      await out.close();
    }
    if (total > 0 && got != total) throw const HttpException('the download was cut');
    return file;
  }
}
