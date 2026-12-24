// The events' pictures and film posters, kept on the phone after the first download. Flutter's own
// NetworkImage keeps them only while the app is open, so each opening downloaded them all again.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';

/// Picture files in the app's cache folder (Android and iOS may empty it when space runs out).
class ImageFiles {
  ImageFiles(this._dir);
  final Future<Directory> _dir;

  static final ImageFiles shared = ImageFiles(() async {
    final d = Directory('${(await getApplicationCacheDirectory()).path}/imagens');
    await d.create(recursive: true);
    unawaited(trim(d).catchError((_) {}));
    return d;
  }());

  /// Told of each download (url, status, ms, bytes), to count it with the app's other requests.
  static void Function(Uri url, int status, int ms, int bytes)? onDownload;

  static const maxBytes = 120 << 20;
  static const maxAge = Duration(days: 30);

  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  final _running = <String, Future<Uint8List>>{};

  /// A stable name for the url (FNV-1a, 64 bits; `hashCode` may change between runs).
  static String fileName(String url) {
    var h = 0xcbf29ce484222325;
    for (final c in url.codeUnits) {
      h = (h ^ c) * 0x100000001b3;
    }
    return '${(h >>> 32).toRadixString(16)}${(h & 0xffffffff).toRadixString(16)}-${url.length}';
  }

  /// The picture's bytes, from the file or, the first time, from its site.
  Future<Uint8List> bytes(String url) => _running[url] ??= _bytes(url).whenComplete(() {
        _running.remove(url);
      });

  Future<Uint8List> _bytes(String url) async {
    final f = File('${(await _dir).path}/${fileName(url)}');
    try {
      final kept = await f.readAsBytes();
      if (kept.isNotEmpty) return kept;
    } on FileSystemException {
      // not downloaded yet
    }
    final data = await _download(Uri.parse(url));
    try {
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsBytes(data);
      await tmp.rename(f.path);
    } on FileSystemException {
      // no space: shown all the same
    }
    return data;
  }

  Future<Uint8List> _download(Uri u) async {
    final sw = Stopwatch()..start();
    var status = 0;
    var size = 0;
    try {
      final r = await (await _client.getUrl(u)).close().timeout(const Duration(seconds: 20));
      status = r.statusCode;
      final out = BytesBuilder(copy: false);
      await for (final part in r.timeout(const Duration(seconds: 20))) {
        out.add(part);
      }
      size = out.length;
      if (status != 200 || size == 0) throw NetworkImageLoadException(statusCode: status, uri: u);
      return out.takeBytes();
    } finally {
      onDownload?.call(u, status, sw.elapsedMilliseconds, size);
    }
  }

  /// Drops files older than [maxAge], then the oldest ones while the folder is over [limit].
  static Future<void> trim(Directory d, {int limit = maxBytes, DateTime? now}) async {
    final since = (now ?? DateTime.now()).subtract(maxAge);
    final files = <(File, FileStat)>[
      await for (final f in d.list())
        if (f is File) (f, await f.stat()),
    ]..sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
    var total = 0;
    for (final (f, s) in files) {
      total += s.size;
      if (total > limit || s.modified.isBefore(since)) await f.delete();
    }
  }
}

/// A picture from the web, kept on the phone.
@immutable
class KeptImage extends ImageProvider<KeptImage> {
  const KeptImage(this.url);
  final String url;

  @override
  Future<KeptImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(KeptImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1, debugLabel: url);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      return await decode(await ui.ImmutableBuffer.fromUint8List(await ImageFiles.shared.bytes(url)));
    } catch (_) {
      // a failure is not remembered: the picture is asked again next time it shows
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) => other is KeptImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}
