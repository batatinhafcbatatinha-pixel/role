import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme.dart';

/// OpenStreetMap's own tiles: no key (CARTO, used before, now asks for one and draws
/// "API KEY REQUIRED"). In the dark theme the same tiles are inverted and lose most of their color,
/// so the pins stand out (one filter over the whole layer, not one per tile).
Widget mapTiles(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  final tiles = TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'br.com.role.role',
    maxZoom: 19,
  );
  return dark ? ColorFiltered(colorFilter: _night, child: tiles) : tiles;
}

/// Brightness inverted, with a third of each color kept as it was (water stays blue).
const _night = ColorFilter.matrix([
  0.10, -0.86, -0.09, 0, 230, //
  -0.26, -0.51, -0.09, 0, 230, //
  -0.26, -0.86, 0.26, 0, 230, //
  0, 0, 0, 1, 0,
]);

/// OpenStreetMap's credit, as its license asks: always readable, over any tile.
Widget mapAttribution(BuildContext context) {
  final p = Palette.of(context);
  return Align(
    alignment: Alignment.bottomLeft,
    child: GestureDetector(
      onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright')),
      child: Container(
        margin: const EdgeInsets.all(6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(color: p.paper.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(4)),
        child: Text('© OpenStreetMap', style: TextStyle(fontSize: 11, color: p.ink)),
      ),
    ),
  );
}
