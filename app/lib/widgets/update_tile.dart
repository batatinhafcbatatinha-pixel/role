import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/update.dart';
import '../theme.dart';

/// The app's version and its update: the first tap looks for a newer release, the second downloads it
/// and opens Android's installer. An iPhone cannot install from here, so there it opens the page.
class UpdateTile extends StatefulWidget {
  const UpdateTile({super.key});

  @override
  State<UpdateTile> createState() => _UpdateTileState();
}

class _UpdateTileState extends State<UpdateTile> {
  static const _installer = MethodChannel('role/update');
  final _updates = Updates();
  String? _version; // this app's
  String? _found; // a newer release
  double? _progress; // of the download
  bool _busy = false;
  String? _note;

  Future<Directory> get _dir async => Directory('${(await getApplicationCacheDirectory()).path}/atualizacao');

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((i) {
      if (mounted) setState(() => _version = i.version);
    }, onError: (_) {});
    // the APK of an update already installed
    _dir.then((d) => d.delete(recursive: true)).then((_) {}, onError: (_) {});
  }

  Future<void> _run(Future<void> Function() job, String failure) async {
    setState(() {
      _busy = true;
      _note = null;
    });
    try {
      await job();
    } catch (_) {
      _note = failure;
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _progress = null;
      });
    }
  }

  void _tap() {
    final found = _found;
    if (found == null) {
      _run(() async {
        final latest = await _updates.latest();
        if (newerVersion(latest, _version!)) {
          _found = latest;
        } else {
          _note = 'Você já está com a versão mais nova.';
        }
      }, 'Não deu para procurar agora. Confira a internet e tente de novo.');
    } else if (Platform.isAndroid) {
      _run(() async {
        final apk = await _updates.download(found, await _dir, (x) {
          // one redraw for each 1%
          if (mounted && (x * 100).floor() != ((_progress ?? -1) * 100).floor()) setState(() => _progress = x);
        });
        await _installer.invokeMethod<void>('install', apk.path);
        _note = 'Confirme a instalação na tela do Android.';
      }, 'Não deu para baixar a atualização. Tente de novo.');
    } else {
      launchUrl(Uri.parse(releasesUrl), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final found = _found, version = _version, progress = _progress;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      title: Text(
        switch (found) {
          null => _busy ? 'Procurando…' : 'Procurar atualização',
          _ when _busy => progress == null ? 'Baixando…' : 'Baixando… ${(progress * 100).floor()}%',
          _ => 'Atualizar para a versão $found',
        },
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [if (version != null) 'Versão instalada: $version.', ?_note].join(' '),
        style: TextStyle(color: p.muted, height: 1.35),
      ),
      trailing: _busy
          ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.ink, value: progress))
          : Icon(found == null ? Icons.chevron_right : Icons.download, color: found == null ? p.muted : p.ink),
      enabled: !_busy && version != null,
      onTap: _tap,
    );
  }
}
