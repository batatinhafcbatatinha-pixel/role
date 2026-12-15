import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:url_launcher/url_launcher.dart';

/// OpenStreetMap data drawn by CARTO, light or dark with the theme; no key needed.
Widget mapTiles(BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return TileLayer(
    urlTemplate: 'https://{s}.basemaps.cartocdn.com/${dark ? 'dark_all' : 'rastertiles/voyager'}/{z}/{x}/{y}{r}.png',
    subdomains: const ['a', 'b', 'c', 'd'],
    retinaMode: RetinaMode.isHighDensity(context),
    userAgentPackageName: 'br.com.role.role',
    maxZoom: 19,
  );
}

Widget mapAttribution(BuildContext context) => RichAttributionWidget(
      showFlutterMapAttribution: false,
      attributions: [
        TextSourceAttribution('OpenStreetMap', onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'))),
        TextSourceAttribution('CARTO', onTap: () => launchUrl(Uri.parse('https://carto.com/attributions'))),
      ],
    );
