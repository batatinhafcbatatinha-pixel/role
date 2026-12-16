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

/// The city with a pin per venue (with how many events it has). Tapping a pin lists its events.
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

class _MapScreenState extends State<MapScreen> {
  final _map = MapController();
  String? _shown;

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
                subtitle: Text('${when(e.start, time: e.timeKnown)} · ${priceLine(e)}'),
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
      appBar: AppBar(title: Text('Mapa · ${city.name}'), centerTitle: false),
      body: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: center,
          initialZoom: 13,
          minZoom: 4,
          interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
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
            for (final p in places)
              Marker(
                point: p.point,
                width: 44,
                height: 44,
                child: GestureDetector(
                  onTap: () => _open(p),
                  child: Container(
                    decoration: BoxDecoration(
                      color: pal.ink,
                      shape: BoxShape.circle,
                      border: Border.all(color: pal.paper, width: 2),
                      boxShadow: const [BoxShadow(blurRadius: 5, color: Color(0x33000000))],
                    ),
                    alignment: Alignment.center,
                    child: Text('${p.events.length}', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: pal.paper)),
                  ),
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
