import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../widgets/event_card.dart';
import '../widgets/map_tiles.dart';

class DetailScreen extends StatefulWidget {
  const DetailScreen({super.key, required this.event});
  final Event event;

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late Event e = widget.event;
  bool loading = false;
  bool fullText = false;

  @override
  void initState() {
    super.initState();
    if (!e.detailed) {
      loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        final full = await AppScope.read(context).withDetails(e);
        if (mounted) setState(() => (e = full, loading = false));
      });
    }
  }

  Future<void> _buy() async {
    final st = AppScope.read(context);
    if (e.sources.isEmpty) return;
    Source? s = e.sources.length == 1 ? e.sources.first : null;
    s ??= await showModalBottomSheet<Source>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Comprar em qual site?', style: TextStyle(fontWeight: FontWeight.w700))),
          for (final src in e.sources)
            ListTile(
              leading: const Icon(Icons.open_in_new),
              title: Text(src.site),
              subtitle: Text(Uri.parse(src.url).host),
              onTap: () => Navigator.pop(ctx, src),
            ),
        ]),
      ),
    );
    if (s == null) return;
    st.markClicked(e, s);
    await launchUrl(Uri.parse(s.url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final st = AppScope.of(context);
    final dist = st.distanceTo(e);
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 220,
          flexibleSpace: FlexibleSpaceBar(background: EventImage(e, height: 260)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
          sliver: SliverList.list(children: [
            if (e.famous)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  Icon(Icons.star, size: 18, color: scheme.primary),
                  const SizedBox(width: 4),
                  Text(e.famousName != null ? 'Famoso: ${e.famousName}' : 'Famoso', style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w600)),
                ]),
              ),
            Text(e.title, style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            _Line(icon: Icons.event, text: longWhen(e.start, time: e.timeKnown)),
            _Line(
              icon: Icons.place_outlined,
              text: [e.venue.name, e.venue.address].whereType<String>().where((x) => x.isNotEmpty).join('\n').ifEmpty(e.venue.city ?? 'Porto Alegre'),
              trailing: dist != null ? distance(dist) : null,
            ),
            if (e.opening != null) _Line(icon: Icons.mic_external_on_outlined, text: 'Show de abertura: ${e.opening}'),
            if (loading) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
            const SizedBox(height: 8),
            _Prices(e),
            if (e.venue.located) ...[
              const SizedBox(height: 20),
              Text('Mapa', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: SizedBox(
                  height: 180,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: LatLng(e.venue.lat!, e.venue.lng!),
                      initialZoom: 15,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
                    ),
                    children: [
                      mapTiles(context),
                      MarkerLayer(markers: [
                        Marker(point: LatLng(e.venue.lat!, e.venue.lng!), width: 40, height: 40, child: Icon(Icons.location_pin, size: 40, color: scheme.primary)),
                      ]),
                      mapAttribution(context),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.directions),
                  label: const Text('Como chegar'),
                  onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${e.venue.lat},${e.venue.lng}'), mode: LaunchMode.externalApplication),
                ),
              ),
            ],
            if (e.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Sobre', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(e.description, maxLines: fullText ? null : 8, overflow: fullText ? null : TextOverflow.fade),
              if (!fullText && e.description.length > 400)
                TextButton(onPressed: () => setState(() => fullText = true), child: const Text('Ler tudo')),
            ],
            if (e.rules != null && e.rules!.isNotEmpty) ...[
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('Regras de meia-entrada e descontos'),
                children: [Text(e.rules!)],
              ),
            ],
          ]),
        ),
      ]),
      bottomNavigationBar: e.sources.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  icon: const Icon(Icons.confirmation_number_outlined),
                  label: Text(e.sources.length == 1 ? 'Comprar no ${e.sources.first.site}' : 'Comprar (${e.sources.length} sites)'),
                  onPressed: _buy,
                ),
              ),
            ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.trailing});
  final IconData icon;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: scheme.onSurfaceVariant),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
        if (trailing != null) Text(trailing!, style: TextStyle(color: scheme.onSurfaceVariant)),
      ]),
    );
  }
}

/// Price table: sectors (full / half), then senior, food-donation and PCD tickets.
class _Prices extends StatelessWidget {
  const _Prices(this.e);
  final Event e;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    String p(double? v) => v == null ? '—' : (v == 0 ? 'Grátis' : money(v));
    String? offer(Offer? o, {String yes = 'Sim'}) => o == null ? null : (o.price != null ? p(o.price) : yes);
    final rows = <(String, String)>[
      if (e.meia != null && e.sectors.every((s) => s.meia == null)) ('Meia-entrada', offer(e.meia, yes: 'Tem (valor no site)')!),
      ('Idosos', offer(e.idoso, yes: 'Tem (valor no site)') ?? 'Não informado'),
      if (e.solidario != null) ('Ingresso solidário', '${offer(e.solidario, yes: 'Tem')}${e.solidario!.note != null ? '\n${e.solidario!.note}' : ''}') else ('Quilo de alimento', 'Não informado'),
      ('PCD', e.pcd == null ? 'Não informado' : (e.pcd!.price != null ? p(e.pcd!.price) : 'Sim, tem acesso/desconto')),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Preços', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(priceLine(e), style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700)),
          ]),
          if (e.sectors.isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(children: [
              const Expanded(child: Text('Setor', style: TextStyle(fontWeight: FontWeight.w600))),
              SizedBox(width: 84, child: Text('Inteira', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant))),
              SizedBox(width: 84, child: Text('Meia', textAlign: TextAlign.right, style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurfaceVariant))),
            ]),
            const Divider(),
            for (final s in e.sectors) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(children: [
                  Expanded(child: Text(s.name)),
                  SizedBox(width: 84, child: Text(p(s.inteira), textAlign: TextAlign.right)),
                  SizedBox(width: 84, child: Text(p(s.meia), textAlign: TextAlign.right)),
                ]),
              ),
              for (final o in s.outros)
                Padding(
                  padding: const EdgeInsets.only(left: 12, bottom: 4),
                  child: Row(children: [Expanded(child: Text(o.$2, style: theme.textTheme.bodySmall)), Text(p(o.$3), style: theme.textTheme.bodySmall)]),
                ),
            ],
            const Divider(),
          ] else
            const SizedBox(height: 8),
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Text(k)),
                Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(color: v == 'Não informado' ? scheme.onSurfaceVariant : null))),
              ]),
            ),
          if (e.sectors.isEmpty && e.detailed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Os valores por setor estão no site de venda.', style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            ),
        ]),
      ),
    );
  }
}
