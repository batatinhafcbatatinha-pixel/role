import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../widgets/event_card.dart';
import '../theme.dart';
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
    final p = Palette.of(context);
    final st = AppScope.of(context);
    final dist = st.distanceTo(e);
    final d = stub(e.start);
    final top = MediaQuery.paddingOf(context).top;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 12),
          child: Row(children: [
            Text(t, style: poster(18, p.ink, weight: FontWeight.w700, spacing: 1)),
            const SizedBox(width: 12),
            Expanded(child: Container(height: 1, color: p.line)),
          ]),
        );
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: 280,
          backgroundColor: p.paper,
          leading: Padding(
            padding: const EdgeInsets.all(8),
            child: Material(
              color: p.paper.withValues(alpha: 0.92),
              shape: const CircleBorder(),
              child: IconButton(
                tooltip: 'Voltar',
                icon: Icon(Icons.arrow_back, color: p.ink, size: 20),
                onPressed: () => Navigator.maybePop(context),
              ),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(background: EventImage(e, height: 280 + top)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          sliver: SliverList.list(children: [
            // date as on a ticket: SÁB 20 MAR · 21h
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(d.day, style: poster(52, p.ink)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.month, style: poster(17, p.accent, weight: FontWeight.w700, spacing: 1)),
                  const SizedBox(height: 3),
                  Text('${d.weekday}${e.timeKnown ? ' · ${hour(e.start).toUpperCase()}' : ''}', style: poster(17, p.muted, weight: FontWeight.w700, spacing: 1)),
                ]),
              ),
              const Spacer(),
              if (e.famous) _FamousMark(e.famousName),
            ]),
            const SizedBox(height: 14),
            Text(e.title, style: TextStyle(fontSize: 25, fontWeight: FontWeight.w600, height: 1.15, color: p.ink)),
            if (!e.timeKnown) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Horário no site de venda', style: TextStyle(color: p.muted))),
            const SizedBox(height: 16),
            _Line(
              icon: Icons.place_outlined,
              text: [e.venue.name, e.venue.address].whereType<String>().where((x) => x.isNotEmpty).join('\n').ifEmpty(e.venue.city ?? 'Porto Alegre'),
              trailing: dist != null ? distance(dist) : null,
            ),
            if (e.opening != null) _Line(icon: Icons.mic_none, text: 'Abertura: ${e.opening}'),
            if (loading) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator(minHeight: 2, borderRadius: BorderRadius.circular(2))),
            heading('INGRESSOS'),
            _Prices(e),
            if (e.venue.located) ...[
              heading('ONDE'),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 190,
                  child: FlutterMap(
                    options: MapOptions(
                      initialCenter: LatLng(e.venue.lat!, e.venue.lng!),
                      initialZoom: 15,
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
                    ),
                    children: [
                      mapTiles(context),
                      MarkerLayer(markers: [
                        Marker(point: LatLng(e.venue.lat!, e.venue.lng!), width: 26, height: 26, child: _Pin(p)),
                      ]),
                      mapAttribution(context),
                    ],
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                  icon: Icon(Icons.north_east, size: 18, color: p.accent),
                  label: const Text('Como chegar'),
                  onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${e.venue.lat},${e.venue.lng}'), mode: LaunchMode.externalApplication),
                ),
              ),
            ],
            if (e.description.isNotEmpty) ...[
              heading('SOBRE'),
              Text(e.description, maxLines: fullText ? null : 9, overflow: fullText ? null : TextOverflow.fade, style: TextStyle(fontSize: 15, height: 1.5, color: p.ink)),
              if (!fullText && e.description.length > 420)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: () => setState(() => fullText = true),
                    child: Text('Ler tudo', style: TextStyle(color: p.accent, fontWeight: FontWeight.w600)),
                  ),
                ),
            ],
            if (e.rules != null && e.rules!.isNotEmpty)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: const EdgeInsets.only(bottom: 12),
                  iconColor: p.ink,
                  collapsedIconColor: p.muted,
                  title: Text('Regras de meia-entrada e descontos', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                  children: [Text(e.rules!, style: TextStyle(height: 1.5, color: p.muted))],
                ),
              ),
          ]),
        ),
      ]),
      bottomNavigationBar: e.sources.isEmpty
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.line))),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(children: [
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(shortPrice(e) == null ? 'preço' : (e.priceFrom == 0 ? 'entrada' : 'a partir de'), style: TextStyle(fontSize: 12.5, color: p.muted)),
                        const SizedBox(height: 3),
                        Text(shortPrice(e) ?? 'NO SITE', style: poster(24, p.ink, weight: FontWeight.w700)),
                      ]),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 52), padding: const EdgeInsets.symmetric(horizontal: 22)),
                      onPressed: _buy,
                      child: Text(e.sources.length == 1 ? 'COMPRAR · ${e.sources.first.site.toUpperCase()}' : 'COMPRAR · ${e.sources.length} SITES'),
                    ),
                  ]),
                ),
              ),
            ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

class _FamousMark extends StatelessWidget {
  const _FamousMark(this.name);
  final String? name;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 9, 4),
      decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(4)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.star_rounded, size: 15, color: p.onAccent),
        const SizedBox(width: 3),
        Text('FAMOSO', style: poster(13, p.onAccent, weight: FontWeight.w700, spacing: 0.8)),
      ]),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin(this.p);
  final Palette p;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: p.accent,
          shape: BoxShape.circle,
          border: Border.all(color: p.paper, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 6, color: Color(0x40000000))],
        ),
      );
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.text, this.trailing});
  final IconData icon;
  final String text;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 1), child: Icon(icon, size: 19, color: p.muted)),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: TextStyle(fontSize: 15, height: 1.35, color: p.ink))),
        if (trailing != null) Text(trailing!, style: TextStyle(color: p.muted)),
      ]),
    );
  }
}

/// Sectors (full and half price), then senior, food-donation and accessibility tickets.
class _Prices extends StatelessWidget {
  const _Prices(this.e);
  final Event e;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    String price(double? v) => v == null ? '—' : (v == 0 ? 'GRÁTIS' : money(v));
    String? offer(Offer? o, String yes) => o == null ? null : (o.price != null ? price(o.price) : yes);
    final perks = <(String, String?, String?)>[
      if (e.meia != null && e.sectors.every((s) => s.meia == null)) ('Meia-entrada', offer(e.meia, 'Tem'), 'estudantes, idosos, PCD e outros com direito'),
      ('Idosos', offer(e.idoso, 'Tem'), e.idoso != null ? '60 anos ou mais' : null),
      ('Quilo de alimento', offer(e.solidario, 'Tem'), e.solidario?.note),
      ('PCD', e.pcd == null ? null : (e.pcd!.price != null ? price(e.pcd!.price) : 'Tem'), e.pcd != null ? 'acesso ou desconto informado' : null),
    ];
    final num = poster(19, p.ink, weight: FontWeight.w700);
    final head = TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: p.muted, letterSpacing: 0.4);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (e.sectors.isNotEmpty) ...[
        Row(children: [
          Expanded(child: Text('SETOR', style: head)),
          SizedBox(width: 86, child: Text('INTEIRA', textAlign: TextAlign.right, style: head)),
          SizedBox(width: 86, child: Text('MEIA', textAlign: TextAlign.right, style: head)),
        ]),
        const SizedBox(height: 6),
        for (final s in e.sectors) ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Expanded(child: Text(s.name, style: TextStyle(fontSize: 15, color: p.ink))),
              SizedBox(width: 86, child: Text(price(s.inteira), textAlign: TextAlign.right, style: num)),
              SizedBox(width: 86, child: Text(price(s.meia), textAlign: TextAlign.right, style: num.copyWith(color: s.meia == null ? p.muted : p.ink))),
            ]),
          ),
          for (final o in s.outros)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 8),
              child: Row(children: [
                Expanded(child: Text(o.$2, style: TextStyle(fontSize: 13, color: p.muted))),
                Text(price(o.$3), style: poster(15, p.muted, weight: FontWeight.w700)),
              ]),
            ),
        ],
        Container(height: 1, color: p.line),
        const SizedBox(height: 16),
      ] else if (e.detailed)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('Os valores por setor estão no site de venda.', style: TextStyle(color: p.muted)),
        ),
      for (final (label, value, note) in perks)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(value != null ? Icons.check_circle : Icons.remove_circle_outline, size: 18, color: value != null ? p.tag : p.line),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: value != null ? p.ink : p.muted)),
                if (note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note, style: TextStyle(fontSize: 13, color: p.muted))),
              ]),
            ),
            Text(value ?? 'não informado', style: value == null || value == 'Tem' ? TextStyle(fontSize: 13.5, color: value == null ? p.muted : p.tag, fontWeight: FontWeight.w600) : num),
          ]),
        ),
    ]);
  }
}
