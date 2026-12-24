// The city the app shows: any Brazilian municipality. Every site is read for it (its slug, its
// state), times are read and shown in its zone, and the map opens on it. Porto Alegre by default.
import 'dart:convert';

import 'parse.dart' show fold;

class City {
  const City(this.name, this.uf, this.lat, this.lng, {this.offset = -3, this.capital = false});
  final String name;
  /// Two letters, upper case ("RS").
  final String uf;
  final double lat, lng;
  /// Hours from UTC (Brasília is -3; Manaus -4; Rio Branco -5).
  final int offset;
  final bool capital;

  /// "porto-alegre": how the sites write it in their addresses.
  String get slug => fold(name).replaceAll(RegExp(r"[^a-z0-9]+"), '-').replaceAll(RegExp(r'^-|-$'), '');

  /// "-03:00", to read the sites' local times.
  String get tz => '${offset < 0 ? '-' : '+'}${offset.abs().toString().padLeft(2, '0')}:00';

  /// The state's full name ("Rio Grande do Sul").
  String get state => stateNames[uf] ?? uf;

  /// The city's name as the sites write it, folded, to compare with theirs.
  bool isNamed(String? s) => fold(s ?? '').trim() == fold(name);

  String get label => '$name, $uf';

  Map<String, Object> toJson() => {'name': name, 'uf': uf, 'lat': lat, 'lng': lng, 'offset': offset, 'capital': capital};

  static City? fromJson(Object? j) => j is Map
      ? City('${j['name']}', '${j['uf']}', (j['lat'] as num).toDouble(), (j['lng'] as num).toDouble(),
          offset: (j['offset'] as num?)?.toInt() ?? -3, capital: j['capital'] == true)
      : null;

  @override
  bool operator ==(Object other) => other is City && other.name == name && other.uf == uf;

  @override
  int get hashCode => Object.hash(name, uf);
}

const portoAlegre = City('Porto Alegre', 'RS', -30.0346, -51.2177, capital: true);

/// The city in use. Set by the app before a refresh; the sites read it.
City place = portoAlegre;

const stateNames = {
  'AC': 'Acre', 'AL': 'Alagoas', 'AP': 'Amapá', 'AM': 'Amazonas', 'BA': 'Bahia', 'CE': 'Ceará',
  'DF': 'Distrito Federal', 'ES': 'Espírito Santo', 'GO': 'Goiás', 'MA': 'Maranhão', 'MT': 'Mato Grosso',
  'MS': 'Mato Grosso do Sul', 'MG': 'Minas Gerais', 'PA': 'Pará', 'PB': 'Paraíba', 'PR': 'Paraná',
  'PE': 'Pernambuco', 'PI': 'Piauí', 'RJ': 'Rio de Janeiro', 'RN': 'Rio Grande do Norte',
  'RS': 'Rio Grande do Sul', 'RO': 'Rondônia', 'RR': 'Roraima', 'SC': 'Santa Catarina', 'SP': 'São Paulo',
  'SE': 'Sergipe', 'TO': 'Tocantins',
};

/// Every municipality, from the bundled `assets/cidades.json` text.
List<City> parseCities(String json) {
  final d = jsonDecode(json) as Map;
  return [
    for (final r in d['cities'] as List)
      City(r[0] as String, r[1] as String, (r[2] as num).toDouble(), (r[3] as num).toDouble(),
          offset: (r[4] as num).toInt(), capital: r[5] == 1),
  ];
}

/// Cities whose name has every word typed (no accents), capitals and exact starts first.
List<City> searchCities(List<City> all, String query, {int limit = 60}) {
  final q = fold(query).replaceAll(RegExp(r'\s+'), ' ').trim();
  if (q.isEmpty) return [for (final c in all) if (c.capital) c]..sort((a, b) => fold(a.name).compareTo(fold(b.name)));
  final words = q.split(' ');
  final hits = [
    for (final c in all)
      if (words.every((w) => '${fold(c.name)} ${c.uf.toLowerCase()}'.contains(w))) c,
  ];
  int rank(City c) {
    final n = fold(c.name);
    return (n == q ? 0 : n.startsWith(q) ? 1 : 2) * 2 + (c.capital ? 0 : 1);
  }

  hits.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : fold(a.name).compareTo(fold(b.name));
  });
  return hits.take(limit).toList();
}

/// The municipality whose center is closest to a point.
City nearestCity(List<City> all, double lat, double lng) {
  City best = all.first;
  var bestD = double.infinity;
  for (final c in all) {
    final d = (c.lat - lat) * (c.lat - lat) + (c.lng - lng) * (c.lng - lng);
    if (d < bestD) {
      bestD = d;
      best = c;
    }
  }
  return best;
}
