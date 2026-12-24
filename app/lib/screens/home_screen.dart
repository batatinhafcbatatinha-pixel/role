import 'dart:async';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/event_card.dart';
import 'city_screen.dart';

/// What began on an earlier day and still runs: courses, seasons, exhibitions.
const ongoing = 'Em andamento';

/// Section a date falls in, when the list is in date order: hoje, amanhã, este fim de semana,
/// esta semana, then by month.
String dayGroup(DateTime start, DateTime now) {
  final l = local(start);
  final n = local(now);
  final today = DateTime(n.year, n.month, n.day);
  final days = DateTime(l.year, l.month, l.day).difference(today).inDays;
  if (days < 0) return ongoing;
  if (days == 0) return 'Hoje';
  if (days == 1) return 'Amanhã';
  final toSunday = 7 - n.weekday; // days until this Sunday
  if (days <= toSunday && l.weekday >= DateTime.friday) return 'Este fim de semana';
  if (days <= toSunday) return 'Esta semana';
  final m = monthNames[l.month - 1];
  final name = '${m[0].toUpperCase()}${m.substring(1)}';
  return l.year == n.year ? name : '$name de ${l.year}';
}

const thisWeek = {'Hoje', 'Amanhã', 'Esta semana', 'Este fim de semana'};

/// The home's list, so that tapping Início while on it goes back to the top.
final homeScroll = ScrollController();

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.visible;
    final empty = st.all.isEmpty;

    // list items: a heading when the section changes (only in date order), then the events
    final items = <Object>[];
    if (st.sortBy == SortBy.date) {
      final now = DateTime.now();
      String? last;
      void add(String g, Event e) {
        if (g != last) items.add(g);
        last = g;
        items.add(e);
      }

      // what already runs would fill the top of the list for days: it comes after this week's events
      final running = [for (final e in list) if (dayGroup(e.start, now) == ongoing) e];
      var placed = false;
      void addRunning() {
        if (placed) return;
        placed = true;
        for (final e in running) {
          add(ongoing, e);
        }
      }

      for (final e in list.skip(running.length)) {
        final g = dayGroup(e.start, now);
        if (!thisWeek.contains(g)) addRunning();
        add(g, e);
      }
      addRunning();
    } else {
      items.addAll(list);
    }

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          // the refresh goes on in the background (the header says "Atualizando…"); the spinner only
          // acknowledges the pull, instead of covering the list for the minutes details take
          onRefresh: () async {
            if (!st.refreshing) unawaited(st.refresh());
            await Future<void>.delayed(const Duration(milliseconds: 700));
          },
          child: CustomScrollView(
            controller: homeScroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              const SliverToBoxAdapter(child: _Header()),
              const SliverToBoxAdapter(child: _SearchRow()),
              const SliverToBoxAdapter(child: _Kinds()),
              if (empty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Empty(
                    title: st.refreshing ? 'Buscando os eventos…' : 'Nenhum evento ainda',
                    text: st.refreshing
                        ? 'Lendo os sites de ingresso de ${st.city.name}. Da próxima vez abre na hora.'
                        : 'Sem internet ou os sites não responderam. Puxe para baixo para tentar de novo.',
                    busy: st.refreshing,
                  ),
                )
              else if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _Empty(
                    title: st.filters.query.isNotEmpty ? 'Nada encontrado' : 'Nenhum evento com esses filtros',
                    text: st.filters.query.isNotEmpty ? 'Tente outra palavra, ou só o nome do artista ou do lugar.' : 'Tire algum filtro para ver mais.',
                    action: ('Limpar', () => st..filters.clear()..changed()),
                  ),
                )
              else
                SliverList.builder(
                  itemCount: items.length,
                  itemBuilder: (_, i) => switch (items[i]) {
                    final String g => _GroupHeading(g),
                    final Event e => EventItem(e, key: ValueKey(e.id)),
                    _ => const SizedBox.shrink(),
                  },
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final n = st.all.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 4, 4),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            InkWell(
              onTap: () => pickCity(context),
              borderRadius: BorderRadius.circular(8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: Text(st.city.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: bold(28, p.ink))),
                Icon(Icons.expand_more, color: p.muted),
              ]),
            ),
            const SizedBox(height: 2),
            Text(
              [
                if (n > 0) n == 1 ? '1 evento' : '$n eventos',
                if (st.refreshing) n > 0 ? 'atualizando…' : 'Atualizando…' else if (n == 0) 'Eventos da cidade',
              ].join(', '),
              style: TextStyle(fontSize: 14, color: p.muted),
            ),
          ]),
        ),
        IconButton(
          tooltip: st.compact ? 'Ver com fotos grandes' : 'Ver em lista compacta',
          onPressed: () => st.compact = !st.compact,
          icon: Icon(st.compact ? Icons.view_agenda_outlined : Icons.view_list_outlined, color: p.ink),
        ),
        IconButton(
          tooltip: 'Ordenar',
          onPressed: () => _sortSheet(context),
          icon: Icon(Icons.swap_vert, color: p.ink),
        ),
      ]),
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
            Navigator.pop(ctx);
            if (v == SortBy.distance && st.position == null) {
              _askLocation(context);
              return;
            }
            st.setSort(v);
          },
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 8), child: Text('Ordenar por', style: bold(18, Palette.of(ctx).ink))),
            const RadioListTile(value: SortBy.date, title: Text('Data')),
            const RadioListTile(value: SortBy.price, title: Text('Menor preço')),
            RadioListTile(
              value: SortBy.distance,
              title: const Text('Mais perto'),
              subtitle: st.position == null ? const Text('Precisa da sua localização') : null,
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
            child: const Text('Permitir'),
          ),
        ],
      ),
    );
  }
}

/// Search box and the button for the other filters (famous, half price, seniors, PCD, food).
class _SearchRow extends StatefulWidget {
  const _SearchRow();

  @override
  State<_SearchRow> createState() => _SearchRowState();
}

class _SearchRowState extends State<_SearchRow> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final f = st.filters;
    // "Limpar" cleared the search: empty the box too
    if (f.query.isEmpty && _text.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && st.filters.query.isEmpty) setState(_text.clear);
      });
    }
    final active = [f.famous, f.meia, f.idoso, f.pcd, f.solidario].where((x) => x).length;
    final none = OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Row(children: [
        Expanded(
          child: TextField(
            controller: _text,
            onChanged: (v) {
              st.search(v);
              setState(() {}); // the clear button
            },
            textInputAction: TextInputAction.search,
            onTapOutside: (_) => FocusScope.of(context).unfocus(),
            style: TextStyle(fontSize: 16, color: p.ink),
            cursorColor: p.ink,
            decoration: InputDecoration(
              hintText: 'Buscar artista, time, lugar',
              hintStyle: TextStyle(color: p.muted),
              filled: true,
              fillColor: p.field,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              prefixIcon: Icon(Icons.search, color: p.muted, size: 22),
              suffixIcon: _text.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Limpar busca',
                      icon: Icon(Icons.cancel, size: 18, color: p.muted),
                      onPressed: () {
                        _text.clear();
                        st.search('');
                        setState(() {});
                      },
                    ),
              border: none,
              enabledBorder: none,
              focusedBorder: none,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Badge(
          isLabelVisible: active > 0,
          label: Text('$active'),
          backgroundColor: p.ink,
          textColor: p.paper,
          child: Material(
            color: p.field,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => _filters(context),
              child: SizedBox(width: 46, height: 46, child: Icon(Icons.tune, color: p.ink, semanticLabel: 'Filtros')),
            ),
          ),
        ),
      ]),
    );
  }

  void _filters(BuildContext context) {
    final st = AppScope.read(context);
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListenableBuilder(
        listenable: st,
        builder: (ctx, _) {
          final f = st.filters;
          Widget sw(String title, String? sub, bool on, void Function(bool) set) => SwitchListTile(
                title: Text(title),
                subtitle: sub == null ? null : Text(sub),
                value: on,
                onChanged: (v) {
                  set(v);
                  st.changed();
                },
              );
          return SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 4),
                child: SizedBox(
                  height: 40,
                  child: Row(children: [
                    Expanded(child: Text('Filtros', style: bold(18, Palette.of(ctx).ink))),
                    if (f.famous || f.meia || f.idoso || f.pcd || f.solidario)
                      TextButton(
                        onPressed: () {
                          f.famous = f.meia = f.idoso = f.pcd = f.solidario = false;
                          st.changed();
                        },
                        child: const Text('Limpar'),
                      ),
                  ]),
                ),
              ),
              sw('Só famosos', 'Artistas, humoristas e times conhecidos', f.famous, (v) => f.famous = v),
              sw('Meia-entrada', null, f.meia, (v) => f.meia = v),
              sw('Ingresso para idosos', null, f.idoso, (v) => f.idoso = v),
              sw('PCD', 'Acesso ou ingresso para pessoas com deficiência', f.pcd, (v) => f.pcd = v),
              sw('Ingresso solidário', 'Desconto levando alimento', f.solidario, (v) => f.solidario = v),
              const SizedBox(height: 8),
            ]),
          );
        },
      ),
    );
  }
}

/// The kinds of event as text tabs: "Tudo", then the kinds there are.
class _Kinds extends StatelessWidget {
  const _Kinds();

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final f = st.filters;
    final present = st.all.map((e) => e.category).toSet();
    final tabs = <(String?, String)>[
      (null, 'Tudo'),
      for (final c in categories.entries)
        if (present.contains(c.key) && c.key != 'outros') (c.key, c.value),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        children: [
          for (final (key, label) in tabs)
            Builder(builder: (context) {
              final on = key == null ? f.categories.isEmpty : (f.categories.length == 1 && f.categories.contains(key));
              return Semantics(
                selected: on,
                button: true,
                child: InkWell(
                  onTap: () {
                    f.categories
                      ..clear()
                      ..addAll([?key]);
                    st.changed();
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const SizedBox(height: 3),
                      Text(label, style: TextStyle(fontSize: 15, fontWeight: on ? FontWeight.w700 : FontWeight.w500, color: on ? p.ink : p.muted)),
                      const SizedBox(height: 6),
                      Container(height: 2, width: 18, color: on ? p.ink : Colors.transparent),
                    ]),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Text(text, style: bold(20, Palette.of(context).ink)),
      );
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
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (busy) ...[const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2)), const SizedBox(height: 18)],
        Text(title, textAlign: TextAlign.center, style: bold(18, p.ink)),
        const SizedBox(height: 6),
        Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: p.muted, height: 1.4)),
        if (action != null) ...[
          const SizedBox(height: 14),
          TextButton(onPressed: action!.$2, child: Text(action!.$1, style: const TextStyle(fontWeight: FontWeight.w600))),
        ],
      ]),
    );
  }
}
