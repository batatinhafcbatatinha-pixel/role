import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../widgets/event_card.dart';
import '../theme.dart';
import '../titles.dart';
import '../widgets/map_tiles.dart';
import '../data/place.dart';

/// The way there, in the maps app the phone comes with: Apple Maps on an iPhone, Google Maps elsewhere.
Uri directions(double lat, double lng) => defaultTargetPlatform == TargetPlatform.iOS
    ? Uri.parse('https://maps.apple.com/?daddr=$lat,$lng')
    : Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$lng');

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
    if (e.sources.isEmpty) return;
    Source? s = e.sources.length == 1 ? e.sources.first : null;
    s ??= await showModalBottomSheet<Source>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const ListTile(title: Text('Abrir qual site?', style: TextStyle(fontWeight: FontWeight.w700))),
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
    await launchUrl(Uri.parse(s.url), mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final st = AppScope.of(context);
    final dist = st.distanceTo(e);
    final priceFrom = e.priceFrom;
    final free = e.isFree || priceFrom == 0;
    final top = MediaQuery.paddingOf(context).top;
    Widget heading(String t) => Padding(
          padding: const EdgeInsets.only(top: 26, bottom: 12),
          child: Text(t, style: bold(19, p.ink)),
        );
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: MediaQuery.sizeOf(context).width / eventAspect,
          backgroundColor: p.paper,
          title: CollapsedTitle(e.shownTitle),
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
          actions: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: Material(
                color: p.paper.withValues(alpha: 0.92),
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: st.isSaved(e) ? 'Tirar dos salvos' : 'Salvar',
                  icon: Icon(st.isSaved(e) ? Icons.bookmark : Icons.bookmark_border, color: p.ink, size: 20),
                  onPressed: () => st.toggleSaved(e),
                ),
              ),
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(background: Padding(padding: EdgeInsets.only(top: top), child: EventImage(e))),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          sliver: SliverList.list(children: [
            Text(e.shownTitle, style: bold(24, p.ink)),
            const SizedBox(height: 14),
            _Line(icon: Icons.calendar_today_outlined, text: running(e)
                  ? 'Até ${longWhen(e.endsAt, time: false).toLowerCase()}\nDesde ${longWhen(e.start, time: false).toLowerCase()}'
                  : longWhen(e.start, time: e.timeKnown) + (e.timeKnown ? '' : '\nHorário no site de venda')),
            _Line(
              icon: Icons.place_outlined,
              text: [if (e.venue.name != null) calmCaps(e.venue.name!.trim()), e.venue.address].whereType<String>().map((x) => x.replaceAll(RegExp(r'\s+'), ' ').trim()).where((x) => x.isNotEmpty).join('\n').ifEmpty(e.venue.city ?? place.name),
              trailing: dist != null ? distance(dist) : null,
            ),
            if (e.opening != null) _Line(icon: Icons.mic_none, text: 'Abertura: ${e.opening}'),
            if (e.famous) _Line(icon: Icons.star_outline, text: e.famousName == null ? 'Atração conhecida' : 'Atração conhecida: ${calmCaps(e.famousName!)}'),
            if (loading) Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: LinearProgressIndicator(minHeight: 2, borderRadius: BorderRadius.circular(2))),
            heading('Ingressos'),
            _Prices(e),
            if (e.venue.located) ...[
              heading('Local'),
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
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
                  icon: Icon(Icons.directions_outlined, size: 19, color: p.ink),
                  label: const Text('Como chegar'),
                  onPressed: () => launchUrl(directions(e.venue.lat!, e.venue.lng!), mode: LaunchMode.externalApplication),
                ),
              ),
            ],
            if (e.description.isNotEmpty) ...[
              heading('Sobre'),
              Text(e.description, maxLines: fullText ? null : 9, overflow: fullText ? null : TextOverflow.fade, style: TextStyle(fontSize: 15, height: 1.5, color: p.ink)),
              if (!fullText && e.description.length > 420)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
                    onPressed: () => setState(() => fullText = true),
                    child: const Text('Ler mais', style: TextStyle(fontWeight: FontWeight.w600, decoration: TextDecoration.underline)),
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
              decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.line, width: 0.6))),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: Row(children: [
                    Expanded(
                      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(priceFrom == null ? 'Preço' : (free ? 'Entrada' : (e.freeToo ? 'Grátis ou a partir de' : 'A partir de')), style: TextStyle(fontSize: 13, color: p.muted)),
                        const SizedBox(height: 1),
                        Text(e.soldOut ? 'Esgotado' : (free ? 'Grátis' : (priceFrom == null ? 'No site' : money(priceFrom))), style: bold(20, p.ink)),
                      ]),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 48), padding: const EdgeInsets.symmetric(horizontal: 22)),
                      onPressed: _buy,
                      child: Text(e.sources.length == 1 ? '${free || e.soldOut ? 'Ver' : 'Comprar'} no ${e.sources.first.site}' : '${free || e.soldOut ? 'Ver' : 'Comprar'} em ${e.sources.length} sites'),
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

/// The title in the top bar, only once the picture has scrolled away under it.
class CollapsedTitle extends StatelessWidget {
  const CollapsedTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final bar = context.dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>();
    final shut = bar != null && bar.currentExtent <= bar.minExtent + 1;
    return AnimatedOpacity(
      opacity: shut ? 1 : 0,
      duration: const Duration(milliseconds: 150),
      child: ExcludeSemantics(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold(17, Palette.of(context).ink))),
    );
  }
}

class _Pin extends StatelessWidget {
  const _Pin(this.p);
  final Palette p;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: p.ink,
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
    String price(double? v) => v == null ? '—' : (v == 0 ? 'Grátis' : money(v));
    String? offer(Offer? o, String yes) => o == null ? null : (o.price != null ? price(o.price) : yes);
    final perks = <(String, String?, String?)>[
      if (e.meia != null && e.sectors.every((s) => s.meia == null)) ('Meia-entrada', offer(e.meia, 'Tem'), 'estudantes, idosos, PCD e outros com direito'),
      ('Idosos', offer(e.idoso, 'Tem'), e.idoso != null ? '60 anos ou mais' : null),
      ('Quilo de alimento', offer(e.solidario, 'Tem'), e.solidario?.note),
      ('PCD', e.pcd == null ? null : (e.pcd!.price != null ? price(e.pcd!.price) : 'Tem'), e.pcd != null ? 'acesso ou desconto informado' : null),
    ];
    final known = [for (final k in perks) if (k.$2 != null) k];
    final unknown = [for (final k in perks) if (k.$2 == null) k.$1 == 'PCD' ? k.$1 : k.$1.toLowerCase()];
    final half = e.sectors.any((s) => s.meia != null);
    final num = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink);
    final head = TextStyle(fontSize: 13, color: p.muted);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (e.sectors.isNotEmpty) ...[
        Row(children: [
          Expanded(child: Text('Setor', style: head)),
          SizedBox(width: 86, child: Text('Inteira', textAlign: TextAlign.right, style: head)),
          if (half) SizedBox(width: 86, child: Text('Meia', textAlign: TextAlign.right, style: head)),
        ]),
        const SizedBox(height: 6),
        for (final s in e.sectors) ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: p.line))),
            child: Row(children: [
              Expanded(child: Text(ticketName(s.name), style: TextStyle(fontSize: 15, color: p.ink))),
              SizedBox(width: 86, child: Text(price(s.inteira), textAlign: TextAlign.right, style: num)),
              if (half) SizedBox(width: 86, child: Text(price(s.meia), textAlign: TextAlign.right, style: num.copyWith(color: s.meia == null ? p.muted : p.ink))),
            ]),
          ),
          for (final o in s.outros)
            Padding(
              padding: const EdgeInsets.only(left: 12, bottom: 8),
              child: Row(children: [
                Expanded(child: Text(ticketName(o.$2), style: TextStyle(fontSize: 13, color: p.muted))),
                Text(price(o.$3), style: TextStyle(fontSize: 13, color: p.muted)),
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
      for (final (label, value, note) in known)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(Icons.check, size: 18, color: p.tag),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink)),
                if (note != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(note, style: TextStyle(fontSize: 13, color: p.muted))),
              ]),
            ),
            Text(value!, style: value == 'Tem' ? TextStyle(fontSize: 13.5, color: p.tag, fontWeight: FontWeight.w600) : num),
          ]),
        ),
      if (unknown.isNotEmpty && e.detailed)
        Text('O site não informa: ${unknown.join(', ')}.', style: TextStyle(fontSize: 13.5, height: 1.4, color: p.muted)),
    ]);
  }
}
