import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../data/geo.dart' show km;
import '../format.dart';
import '../theme.dart';
import '../widgets/event_card.dart';
import '../widgets/map_tiles.dart';

/// The city with a pin per venue; venues too close to tell apart at the zoom become one round mark
/// with their count, which zooms in when tapped. Tapping a pin lists its events.
/// It opens on the city, or on the person's place (a home pin) when location is on and it is near.
class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _Place {
  _Place(this.point, this.name);
  final LatLng point;
  final String name;
  final List<Event> events = [];
}

/// The pins' color: the coral of the app's icon.
const _coral = Color(0xFFFF5A4E);

/// Venues near enough on screen to be drawn as one mark.
class _Group {
  _Group(this.first, this.x, this.y) : places = [first];
  final _Place first;
  final List<_Place> places;
  double x, y;
  int get events => places.fold(0, (n, p) => n + p.events.length);
  LatLng get center => LatLng(
        places.map((p) => p.point.latitude).reduce((a, b) => a + b) / places.length,
        places.map((p) => p.point.longitude).reduce((a, b) => a + b) / places.length,
      );
}

/// Greedy grouping in screen pixels at [zoom]: a venue within [gap] px of a group joins it.
List<_Group> _groups(List<_Place> places, double zoom, {double gap = 56}) {
  final scale = 256 * math.pow(2, zoom);
  ({double x, double y}) px(LatLng p) {
    final s = math.sin(p.latitude * math.pi / 180);
    return (x: (p.longitude + 180) / 360 * scale, y: (0.5 - math.log((1 + s) / (1 - s)) / (4 * math.pi)) * scale);
  }

  final out = <_Group>[];
  for (final p in [...places]..sort((a, b) => b.events.length.compareTo(a.events.length))) {
    final q = px(p.point);
    final near = out.where((g) => (g.x - q.x).abs() < gap && (g.y - q.y).abs() < gap).firstOrNull;
    if (near == null) {
      out.add(_Group(p, q.x, q.y));
    } else {
      near.places.add(p);
    }
  }
  return out;
}

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  String? _shown;
  double _zoom = 13;

  List<_Place> _places(List<Event> events) {
    final byKey = <String, _Place>{};
    for (final e in events) {
      if (!e.venue.located) continue;
      final key = '${e.venue.lat!.toStringAsFixed(4)},${e.venue.lng!.toStringAsFixed(4)}';
      byKey.putIfAbsent(key, () => _Place(LatLng(e.venue.lat!, e.venue.lng!), e.venue.name ?? 'Local')).events.add(e);
    }
    return byKey.values.toList();
  }

  void _open(_Place p) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.9,
        builder: (_, scroll) => ListView(
          controller: scroll,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
              child: Text(p.name, style: bold(20, Palette.of(ctx).ink)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(p.events.length == 1 ? '1 evento' : '${p.events.length} eventos', style: TextStyle(color: Palette.of(ctx).muted)),
            ),
            for (final e in p.events..sort((a, b) => a.start.compareTo(b.start)))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 64, height: 52, child: EventImage(e, height: 52))),
                title: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${eventWhen(e)} · ${priceLine(e)}'),
                onTap: () {
                  Navigator.pop(ctx);
                  openEvent(context, e);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final pal = Palette.of(context);
    final places = _places(st.all.where(st.filters.test).toList());
    final home = st.position != null ? LatLng(st.position!.latitude, st.position!.longitude) : null;
    final city = st.city;
    final homeNear = home != null && km(home.latitude, home.longitude, city.lat, city.lng) < 60;
    final center = homeNear ? home : LatLng(city.lat, city.lng);
    // the first time, and whenever the city or the home's nearness changes, the map goes there
    final view = '${city.label} $homeNear';
    if (_shown != view) {
      final first = _shown == null;
      _shown = view;
      if (!first) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          try {
            _map.move(center, 13);
          } catch (_) {}
        });
      }
    }
    return Scaffold(
      appBar: AppBar(title: Text('Mapa · ${city.name}'), centerTitle: false, actions: [
        // the map follows the filters chosen on Início: say so, and let them go
        if (st.filters.any) TextButton(onPressed: () => st..filters.clear()..changed(), child: const Text('Tirar filtros')),
      ]),
      body: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: center,
          initialZoom: 13,
          minZoom: 4,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          // regroup the venues when the zoom changes by a quarter step or more
          onPositionChanged: (camera, _) {
            if ((camera.zoom - _zoom).abs() >= 0.25) setState(() => _zoom = camera.zoom);
          },
        ),
        children: [
          mapTiles(context),
          MarkerLayer(markers: [
            if (home != null)
              Marker(
                point: home,
                width: 36,
                height: 36,
                child: Container(
                  decoration: BoxDecoration(color: pal.ink, shape: BoxShape.circle, border: Border.all(color: pal.paper, width: 2.5)),
                  child: Icon(Icons.home_rounded, size: 19, color: pal.paper),
                ),
              ),
            for (final g in _groups(places, _zoom))
              if (g.places.length == 1)
                Marker(
                  point: g.first.point,
                  width: 46,
                  height: 46,
                  alignment: Alignment.topCenter,
                  child: GestureDetector(onTap: () => _open(g.first), child: _Pin(g.first.events.length)),
                )
              else
                Marker(
                  point: g.center,
                  width: 46,
                  height: 46,
                  child: GestureDetector(
                    onTap: () => _map.move(g.center, math.min(_zoom + 2, 18)),
                    child: _Bunch(g.events),
                  ),
                ),
          ]),
          mapAttribution(context),
        ],
      ),
      floatingActionButton: home == null
          ? null
          : FloatingActionButton.small(
              backgroundColor: pal.paper,
              foregroundColor: pal.ink,
              elevation: 2,
              tooltip: 'Minha casa',
              onPressed: () => _map.move(home, 14),
              child: const Icon(Icons.my_location),
            ),
    );
  }
}

/// One venue: a coral pin, with a small count when it has more than one event.
class _Pin extends StatelessWidget {
  const _Pin(this.count);
  final int count;

  @override
  // Icons.location_on's head is centered at (12, 9) of its 24 grid, 7 wide: at 46 px, (23, 17.25)
  Widget build(BuildContext context) => SizedBox(
        width: 46,
        height: 46,
        child: Stack(clipBehavior: Clip.none, children: [
          const Icon(Icons.location_on, size: 46, color: _coral, shadows: [Shadow(blurRadius: 5, color: Color(0x66000000))]),
          Positioned(
            left: count > 1 ? 14 : 17,
            top: count > 1 ? 8.25 : 11.25,
            child: Container(
              width: count > 1 ? 18 : 12,
              height: count > 1 ? 18 : 12,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
              child: count > 1
                  ? Text('$count', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: _coral, height: 1))
                  : null,
            ),
          ),
        ]),
      );
}

/// Several venues close together: a soft coral disc with the number of events, sized by it.
class _Bunch extends StatelessWidget {
  const _Bunch(this.count);
  final int count;

  @override
  Widget build(BuildContext context) {
    final size = count < 10 ? 34.0 : (count < 50 ? 40.0 : 46.0);
    return Center(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: _coral,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x40000000)), BoxShadow(spreadRadius: 5, color: Color(0x33FF5A4E))],
        ),
        child: Text('$count', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Colors.white)),
      ),
    );
  }
}
