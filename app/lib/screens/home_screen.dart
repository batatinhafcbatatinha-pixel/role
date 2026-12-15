import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../widgets/event_card.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.visible;
    final empty = st.all.isEmpty;
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: st.refresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              snap: true,
              title: const Text('Rolê em Porto Alegre', style: TextStyle(fontWeight: FontWeight.w700)),
              actions: [
                if (st.refreshing)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                IconButton(
                  tooltip: 'Ordenar',
                  icon: const Icon(Icons.sort),
                  onPressed: () => _sortSheet(context),
                ),
              ],
            ),
            const SliverToBoxAdapter(child: _FilterBar()),
            if (empty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (st.refreshing) const CircularProgressIndicator() else const Icon(Icons.wifi_off, size: 40),
                      const SizedBox(height: 16),
                      Text(st.refreshing ? 'Juntando os eventos dos sites de ingresso…' : 'Sem eventos ainda. Puxe para baixo para tentar de novo.',
                          textAlign: TextAlign.center),
                    ]),
                  ),
                ),
              )
            else if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    const Text('Nenhum evento com esses filtros.'),
                    TextButton(onPressed: () => st..filters.clear()..changed(), child: const Text('Limpar filtros')),
                  ]),
                ),
              )
            else
              SliverList.builder(itemCount: list.length, itemBuilder: (_, i) => EventCard(list[i], key: ValueKey(list[i].id))),
            const SliverToBoxAdapter(child: SizedBox(height: 16)),
          ],
        ),
      ),
    );
  }

  void _sortSheet(BuildContext context) {
    final st = AppScope.read(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: RadioGroup<SortBy>(
          groupValue: st.sortBy,
          onChanged: (v) {
            if (v == null) return;
            if (v == SortBy.distance && st.position == null) {
              Navigator.pop(ctx);
              _askLocation(context);
              return;
            }
            st.setSort(v);
            Navigator.pop(ctx);
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ListTile(title: Text('Ordenar por', style: TextStyle(fontWeight: FontWeight.w700))),
            const RadioListTile(value: SortBy.date, title: Text('Data')),
            const RadioListTile(value: SortBy.price, title: Text('Menor preço')),
            RadioListTile(
              value: SortBy.distance,
              title: const Text('Mais perto de mim'),
              subtitle: st.position == null ? const Text('Precisa da sua localização') : null,
            ),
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
        content: const Text('Para ordenar pelos eventos mais perto, o Rolê precisa saber onde você está. Ela fica só no seu celular. Dá para desligar em Ajustes.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Agora não')),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await st.setUseLocation(true);
              if (st.position != null) st.setSort(SortBy.distance);
            },
            child: const Text('Liberar'),
          ),
        ],
      ),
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
    Widget chip(String label, bool on, VoidCallback toggle, {IconData? icon}) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: FilterChip(
            avatar: icon != null ? Icon(icon, size: 16) : null,
            label: Text(label),
            selected: on,
            onSelected: (_) {
              toggle();
              st.changed();
            },
          ),
        );
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
        children: [
          chip('Só famosos', f.famous, () => f.famous = !f.famous, icon: Icons.star),
          chip('PCD', f.pcd, () => f.pcd = !f.pcd, icon: Icons.accessible),
          chip('Idoso', f.idoso, () => f.idoso = !f.idoso),
          chip('Meia-entrada', f.meia, () => f.meia = !f.meia),
          chip('Solidário', f.solidario, () => f.solidario = !f.solidario),
          for (final c in categories.entries)
            if (present.contains(c.key))
              chip(c.value, f.categories.contains(c.key), () => f.categories.contains(c.key) ? f.categories.remove(c.key) : f.categories.add(c.key)),
        ],
      ),
    );
  }
}
