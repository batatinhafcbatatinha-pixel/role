// Coordinates for venues the sites give only by name (OpenStreetMap's Nominatim, one request a
// second), remembered on the phone for good: venues do not move.
import 'dart:math';

import 'event.dart';
import 'net.dart';
import 'parse.dart';
import 'place.dart';
import 'store.dart';

const _known = {
  'arena do gremio': [-29.97393, -51.19504],
  'estadio beira-rio': [-30.06556, -51.23583],
  'beira-rio': [-30.06556, -51.23583],
  'estadio jose pinheiro borda': [-30.06556, -51.23583],
  // ESPN's name for São José's stadium, which OpenStreetMap only knows as Passo d'Areia
  "francisco novelletto neto (passo d'areia)": [-30.00661, -51.17361],
  "estadio passo d'areia": [-30.00661, -51.17361],
};

class Geo {
  Geo(this.net, this.store);
  final Net net;
  final Store store;

  Future<List<double>?> _search(String q) async {
    final url = 'https://nominatim.openstreetmap.org/search?format=jsonv2&limit=1&countrycodes=br&q=${Uri.encodeQueryComponent(q)}';
    final d = await net.json(url, headers: {'User-Agent': appUa}, tries: 2); // throws on failure: nothing is remembered
    if (d is List && d.isNotEmpty) return [double.parse(d[0]['lat']), double.parse(d[0]['lon'])];
    return null;
  }

  /// Fills the venue's coordinates when missing. A failed search is not remembered (tried next time).
  Future<void> locate(Venue v) async {
    final name = v.name;
    if (v.located) {
      if (name != null) store.venues.putIfAbsent(venueKey(name), () => [v.lat!, v.lng!]);
      return;
    }
    if (name == null || name.isEmpty) return;
    final key = venueKey(name);
    List<double>? hit = (place == portoAlegre ? _known[fold(name)] : null) ?? (store.venues[key]?.cast<double>());
    if (hit == null && !store.venues.containsKey(key)) {
      try {
        hit = await _search('$name, ${place.name}, ${place.uf}') ?? (v.address != null ? await _search('${v.address}, ${place.name}, ${place.uf}') : null);
        store.venues[key] = hit;
      } catch (_) {
        return;
      }
    }
    if (hit != null) {
      v.lat = hit[0];
      v.lng = hit[1];
    }
  }
}

/// A venue's key in the kept coordinates: its name in its city (two cities have a "Teatro Municipal").
String venueKey(String name) => place == portoAlegre ? fold(name) : '${fold(name)}|${place.slug}-${place.uf.toLowerCase()}';

/// Distance in km between two points.
double km(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return 2 * r * asin(sqrt(a));
}
