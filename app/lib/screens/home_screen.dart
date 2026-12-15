import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/event_card.dart';

/// Section a date falls in, when the list is in date order: hoje, amanhã, este fim de semana,
/// esta semana, then by month.
String dayGroup(DateTime start, DateTime now) {
  final l = local(start);
  final n = local(now);
  final today = DateTime(n.year, n.month, n.day);
  final days = DateTime(l.year, l.month, l.day).difference(today).inDays;
  if (days <= 0) return 'Hoje';
  if (days == 1) return 'Amanhã';
  final toSunday = 7 - n.weekday; // days until this Sunday
  if (days <= toSunday && l.weekday >= DateTime.friday) return 'Este fim de semana';
  if (days <= toSunday) return 'Esta semana';
  final m = monthNames[l.month - 1];
  final name = '${m[0].toUpperCase()}${m.substring(1)}';
  return l.year == n.year ? name : '$name de ${l.year}';
}

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final list = st.visible;
    final empty = st.all.isEmpty;

    // list items: a heading when the section changes (only in date order), then the tickets
    final items = <Object>[];
    if (st.sortBy == SortBy.date) {
      final now = DateTime.now();
      String? last;
      for (final e in list) {
        final g = dayGroup(e.start, now);
        if (g != last) items.add(g);
        last = g;
        items.add(e);
      }
    } else {
      items.addAll(list);
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: p.accent,
          backgroundColor: p.card,
          onRefresh: st.refresh,
          child: CustomScrollView(slivers: [
            SliverToBoxAdapter(child: _Header(count: st.all.length)),
            const SliverToBoxAdapter(child: _FilterBar()),
            if (empty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Empty(
                  title: st.refreshing ? 'Juntando os eventos…' : 'Nada por aqui ainda',
                  text: st.refreshing
                      ? 'Lendo os sites de ingresso de Porto Alegre. Na próxima vez abre na hora.'
                      : 'Sem internet ou os sites não responderam. Puxe para baixo para tentar de novo.',
                  busy: st.refreshing,
                ),
              )
            else if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Empty(
                  title: 'Nenhum rolê com esses filtros',
                  text: 'Tire algum filtro para ver mais.',
                  action: ('Limpar filtros', () => st..filters.clear()..changed()),
                ),
              )
            else
              SliverList.builder(
                itemCount: items.length,
                itemBuilder: (_, i) => switch (items[i]) {
                  final String g => _GroupHeading(g),
                  final Event e => EventCard(e, key: ValueKey(e.id)),
                  _ => const SizedBox.shrink(),
                },
              ),
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
          ]),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final sortLabel = switch (st.sortBy) { SortBy.date => 'Data', SortBy.price => 'Preço', SortBy.distance => 'Distância' };
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text('rolê', style: poster(46, p.ink, spacing: -0.5)),
              Padding(
                padding: const EdgeInsets.only(left: 3, bottom: 7),
                child: Container(width: 9, height: 9, decoration: BoxDecoration(color: p.accent, shape: BoxShape.circle)),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Text(
                count == 0 ? 'Porto Alegre' : 'Porto Alegre · $count eventos',
                style: TextStyle(fontSize: 14, color: p.muted),
              ),
              if (st.refreshing) ...[
                const SizedBox(width: 8),
                SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.6, color: p.muted)),
              ],
            ]),
          ]),
        ),
        TextButton.icon(
          onPressed: () => _sortSheet(context),
          icon: Icon(Icons.swap_vert, size: 18, color: p.ink),
          label: Text(sortLabel, style: TextStyle(color: p.ink, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  void _sortSheet(BuildContext context) {
    final st = AppScope.read(context);
    final p = Palette.of(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: RadioGroup<SortBy>(
          groupValue: st.sortBy,
          onChanged: (v) {
            if (v == null) return;
            Navigator.pop(ctx);
            if (v == SortBy.distance && st.position == null) {
              _askLocation(context);
              return;
            }
            st.setSort(v);
          },
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 8), child: Text('ORDENAR POR', style: poster(20, p.ink))),
            const RadioListTile(value: SortBy.date, title: Text('Data'), subtitle: Text('Os mais próximos primeiro')),
            const RadioListTile(value: SortBy.price, title: Text('Preço'), subtitle: Text('Os mais baratos primeiro')),
            RadioListTile(
              value: SortBy.distance,
              title: const Text('Distância'),
              subtitle: Text(st.position == null ? 'Precisa da sua localização' : 'Os mais perto de você primeiro'),
            ),
            const SizedBox(height: 8),
          ]),
        ),
      ),
    );
  }

  void _askLocation(BuildContext context) {
    final st = AppScope.read(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Usar sua localização?'),
        content: const Text('Para mostrar o que está mais perto, o Rolê precisa saber onde você está. Ela fica só no seu celular e dá para desligar em Ajustes.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Agora não')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await st.setUseLocation(true);
              if (st.position != null) st.setSort(SortBy.distance);
            },
            child: const Text('LIBERAR'),
          ),
        ],
      ),
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
      child: Row(children: [
        Text(text.toUpperCase(), style: poster(17, p.ink, weight: FontWeight.w700, spacing: 1)),
        const SizedBox(width: 12),
        Expanded(child: Container(height: 1, color: p.line)),
      ]),
    );
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar();

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final f = st.filters;
    final present = st.all.map((e) => e.category).toSet();
    Widget chip(String label, bool on, VoidCallback toggle, {IconData? icon}) => _Chip(label: label, on: on, icon: icon, onTap: () {
          toggle();
          st.changed();
        });
    return SizedBox(
      height: 54,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 8, 10, 10),
        children: [
          chip('Só famosos', f.famous, () => f.famous = !f.famous, icon: Icons.star_rounded),
          for (final c in categories.entries)
            if (present.contains(c.key))
              chip(c.value, f.categories.contains(c.key), () => f.categories.contains(c.key) ? f.categories.remove(c.key) : f.categories.add(c.key)),
          chip('Meia-entrada', f.meia, () => f.meia = !f.meia),
          chip('Idoso', f.idoso, () => f.idoso = !f.idoso),
          chip('PCD', f.pcd, () => f.pcd = !f.pcd),
          chip('Solidário', f.solidario, () => f.solidario = !f.solidario),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.on, required this.onTap, this.icon});
  final String label;
  final IconData? icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? p.ink : Colors.transparent,
          shape: StadiumBorder(side: BorderSide(color: on ? p.ink : p.line)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (icon != null) Padding(padding: const EdgeInsets.only(right: 4), child: Icon(icon, size: 16, color: on ? p.paper : p.accent)),
                  Text(label, style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: on ? p.paper : p.ink)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.title, required this.text, this.busy = false, this.action});
  final String title;
  final String text;
  final bool busy;
  final (String, VoidCallback)? action;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 24, 32, 80),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (busy) ...[SizedBox(width: 160, child: LinearProgressIndicator(minHeight: 3, borderRadius: BorderRadius.circular(2))), const SizedBox(height: 20)],
        Text(title.toUpperCase(), style: poster(30, p.ink)),
        const SizedBox(height: 10),
        Text(text, style: TextStyle(fontSize: 15, color: p.muted, height: 1.4)),
        if (action != null) ...[
          const SizedBox(height: 16),
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: p.ink, side: BorderSide(color: p.ink), shape: const StadiumBorder()),
            onPressed: action!.$2,
            child: Text(action!.$1),
          ),
        ],
      ]),
    );
  }
}
