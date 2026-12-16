import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

/// OpenStreetMap's own tiles: no key (CARTO, used before, now asks for one and draws
/// "API KEY REQUIRED"). In the dark theme the same tiles are inverted to a dark map.
Widget mapTiles(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'br.com.role.role',
    maxZoom: 19,
    tileBuilder: dark ? darkModeTileBuilder : null,
  );
}

Widget mapAttribution(BuildContext context) => RichAttributionWidget(
      showFlutterMapAttribution: false,
      attributions: [
        TextSourceAttribution('OpenStreetMap', onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'))),
      ],
    );
