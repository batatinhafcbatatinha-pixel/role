import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../widgets/event_card.dart';
import '../widgets/map_tiles.dart';

/// The city with a pin per venue (with how many events it has). Tapping a pin lists its events.
/// With location on, the map starts at the person's place, shown as a home pin.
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
  bool _centeredOnHome = false;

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
            ListTile(
              title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18)),
              subtitle: Text(p.events.length == 1 ? '1 evento' : '${p.events.length} eventos'),
            ),
            for (final e in p.events..sort((a, b) => a.start.compareTo(b.start)))
              ListTile(
                leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 64, height: 48, child: EventImage(e, height: 48))),
                title: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis),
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
    final scheme = Theme.of(context).colorScheme;
    final places = _places(st.all.where(st.filters.test).toList());
    final home = st.position != null ? LatLng(st.position!.latitude, st.position!.longitude) : null;
    if (home != null && !_centeredOnHome) {
      _centeredOnHome = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          _map.move(home, 13);
        } catch (_) {}
      });
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Mapa', style: TextStyle(fontWeight: FontWeight.w700))),
      body: FlutterMap(
        mapController: _map,
        options: MapOptions(
          initialCenter: home ?? const LatLng(-30.0346, -51.2177),
          initialZoom: 13,
          minZoom: 9,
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
                  decoration: BoxDecoration(color: scheme.tertiary, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                  child: Icon(Icons.home, size: 20, color: scheme.onTertiary),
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
                      color: p.events.any((e) => e.famous) ? scheme.primary : scheme.secondary,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black26)],
                    ),
                    alignment: Alignment.center,
                    child: Text('${p.events.length}', style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w700)),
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
              tooltip: 'Minha casa',
              onPressed: () => _map.move(home, 14),
              child: const Icon(Icons.my_location),
            ),
    );
  }
}
