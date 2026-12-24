import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../data/cinema.dart';
import '../data/images.dart';
import '../data/net.dart' show forEachLimit;
import '../data/geo.dart' show km;
import '../format.dart' show money;
import '../theme.dart';
import 'city_screen.dart';
import 'detail_screen.dart' show CollapsedTitle;

/// The films showing in the city's cinemas, as posters. Tapping one shows its sessions by day.
class CinemaScreen extends StatefulWidget {
  const CinemaScreen({super.key});

  @override
  State<CinemaScreen> createState() => _CinemaScreenState();
}

class _CinemaScreenState extends State<CinemaScreen> {
  String? _cityLabel;
  String? _cityId;
  Future<List<Movie>>? _movies;
  bool _noCinemas = false;
  String? _error;

  void _load({bool fresh = false}) {
    final st = AppScope.read(context);
    final city = st.city;
    _cityLabel = city.label;
    _noCinemas = false;
    _error = null;
    _movies = () async {
      try {
        final id = await st.cinema.cityId(city);
        if (id == null) {
          if (mounted) setState(() => _noCinemas = true);
          return <Movie>[];
        }
        _cityId = id;
        final list = await st.cinema.movies(id, fresh: fresh);
        // the list names films with no session here: ask each one's days, quietly, and drop those
        var asked = false;
        unawaited(forEachLimit(list, 4, (m) async {
          if (st.cinema.hasSessions(id, m.id) == null) asked = true;
          await st.cinema.days(id, m.id, maxAge: fresh ? const Duration(hours: 1) : const Duration(hours: 12));
          if (mounted) setState(() {});
        }).then((_) => asked ? st.cinema.keep() : null));
        return list;
      } catch (e) {
        if (mounted) setState(() => _error = 'Não consegui ler os cinemas agora. Puxe para tentar de novo.');
        return <Movie>[];
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    if (_cityLabel != st.city.label) _load();
    return Scaffold(
      appBar: AppBar(
        // the city is changed by its name, as on Início
        title: InkWell(
          onTap: () => pickCity(context),
          borderRadius: BorderRadius.circular(8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: Text('Cinema em ${st.city.name}', overflow: TextOverflow.ellipsis)),
            Icon(Icons.expand_more, color: p.muted),
          ]),
        ),
        centerTitle: false,
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(() => _load(fresh: true));
          await _movies;
        },
        child: FutureBuilder<List<Movie>>(
          future: _movies,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final id = _cityId;
            final list = [
              for (final m in snap.data ?? const <Movie>[])
                if (id == null || st.cinema.hasSessions(id, m.id) != false) m,
            ];
            if (list.isEmpty) {
              return ListView(children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 120, 32, 0),
                  child: Column(children: [
                    Text(_noCinemas ? 'Sem cinemas aqui' : 'Nenhum filme', style: bold(18, p.ink)),
                    const SizedBox(height: 6),
                    Text(
                      _error ??
                          (_noCinemas
                              ? 'O Ingresso.com não vende sessões em ${st.city.name}. Escolha uma cidade vizinha.'
                              : 'Nenhum filme em cartaz agora.'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, height: 1.4, color: p.muted),
                    ),
                  ]),
                ),
              ]);
            }
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 140,
                mainAxisSpacing: 16,
                crossAxisSpacing: 12,
                childAspectRatio: 0.5,
              ),
              itemCount: list.length,
              itemBuilder: (_, i) => _Poster(list[i], onTap: () => _open(list[i])),
            );
          },
        ),
      ),
    );
  }

  void _open(Movie m) {
    final id = _cityId;
    if (id == null) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => MovieScreen(movie: m, cityId: id)));
  }
}

class _Poster extends StatelessWidget {
  const _Poster(this.movie, {required this.onTap});
  final Movie movie;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AspectRatio(
          aspectRatio: 2 / 3,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Stack(fit: StackFit.expand, children: [
              _Picture(movie.poster, icon: Icons.movie_outlined),
              if (movie.preSale) const Positioned(left: 6, top: 6, child: _Tag('Pré-venda')),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text(movie.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: bold(14, p.ink)),
        const SizedBox(height: 2),
        Text(
          [if (movie.genres.isNotEmpty) movie.genres.first, if (movie.rating != null) movie.rating!].join(', '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: p.muted),
        ),
      ]),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture(this.url, {required this.icon});
  final String? url;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final empty = Container(color: p.field, alignment: Alignment.center, child: Icon(icon, color: p.muted, size: 32));
    final u = url;
    if (u == null) return empty;
    return LayoutBuilder(builder: (context, c) => Image(
      image: ResizeImage(KeptImage(u), width: (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).round()),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, _, _) => empty,
      frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : Container(color: p.field),
    ));
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xE6000000), borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
      );
}

/// A film: its picture and synopsis, the days with sessions, and each cinema's times that day.
class MovieScreen extends StatefulWidget {
  const MovieScreen({super.key, required this.movie, required this.cityId});
  final Movie movie;
  final String cityId;

  @override
  State<MovieScreen> createState() => _MovieScreenState();
}

class _MovieScreenState extends State<MovieScreen> {
  List<String>? _days;
  String? _day;
  Future<List<Showing>>? _showings;
  bool _more = false;
  String? _error;
  // sessions that begin while the screen is open leave it
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(minutes: 1), (_) {
      if (!mounted) return;
      setState(() {
        final days = _days == null ? null : comingDays(_days!);
        _days = days;
        // past midnight, yesterday's chip goes and the next day shows
        if (days != null && days.isNotEmpty && !days.contains(_day)) _pick(days.first);
      });
    });
    final st = AppScope.read(context);
    st.cinema.days(widget.cityId, widget.movie.id).then((d) {
      if (!mounted) return;
      setState(() {
        _days = d;
        if (d.isNotEmpty) _pick(d.first);
      });
    }, onError: (_) {
      if (mounted) setState(() => _error = 'Não consegui ler as sessões agora.');
    });
  }

  void _pick(String day) {
    _day = day;
    _showings = AppScope.read(context).cinema.showings(widget.cityId, widget.movie.id, day);
  }

  String _dayLabel(String d) {
    // days counted in the city's time, whatever the phone's zone
    final date = DateTime.parse(d);
    final days = DateTime.utc(date.year, date.month, date.day).difference(DateTime.parse('${cityToday()}T00:00:00Z')).inDays;
    if (days == 0) return 'Hoje';
    if (days == 1) return 'Amanhã';
    final s = DateFormat("EEE d/MM", 'pt_BR').format(date).replaceAll('.', '');
    return '${s[0].toUpperCase()}${s.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.movie;
    final p = Palette.of(context);
    final st = AppScope.of(context);
    final info = [
      if (m.minutes != null && m.minutes! > 0) '${m.minutes! ~/ 60}h${(m.minutes! % 60).toString().padLeft(2, '0')}',
      if (m.rating != null) m.rating!,
      ...m.genres.take(2),
    ].join(', ');
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          pinned: true,
          expandedHeight: MediaQuery.sizeOf(context).width / 1.78,
          backgroundColor: p.paper,
          title: CollapsedTitle(m.title),
          leading: Padding(
            padding: const EdgeInsets.all(8),
            child: Material(
              color: p.paper.withValues(alpha: 0.92),
              shape: const CircleBorder(),
              child: IconButton(tooltip: 'Voltar', icon: Icon(Icons.arrow_back, color: p.ink, size: 20), onPressed: () => Navigator.maybePop(context)),
            ),
          ),
          flexibleSpace: FlexibleSpaceBar(
            background: Padding(padding: EdgeInsets.only(top: top), child: _Picture(m.banner ?? m.poster, icon: Icons.movie_outlined)),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          sliver: SliverList.list(children: [
            Text(m.title, style: bold(24, p.ink)),
            if (info.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(info, style: TextStyle(fontSize: 14, color: p.muted)),
            ],
            if (m.synopsis.isNotEmpty) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: () => setState(() => _more = !_more),
                child: Text(m.synopsis, maxLines: _more ? null : 4, overflow: _more ? null : TextOverflow.ellipsis, style: TextStyle(fontSize: 15, height: 1.45, color: p.ink)),
              ),
            ],
            const SizedBox(height: 22),
            Text('Sessões', style: bold(19, p.ink)),
            const SizedBox(height: 10),
            if (_error != null) Text(_error!, style: TextStyle(color: p.muted)),
            if (_days == null && _error == null) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            if (_days != null && _days!.isEmpty) Text('Sem sessões marcadas.', style: TextStyle(color: p.muted)),
            if (_days != null && _days!.isNotEmpty)
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _days!.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, i) {
                    final d = _days![i];
                    return ChoiceChip(
                      label: Text(_dayLabel(d)),
                      selected: d == _day,
                      onSelected: (_) => setState(() => _pick(d)),
                    );
                  },
                ),
              ),
            if (_showings != null)
              FutureBuilder<List<Showing>>(
                future: _showings,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
                  }
                  if (snap.hasError) return Padding(padding: const EdgeInsets.only(top: 16), child: Text('Não consegui ler as sessões agora.', style: TextStyle(color: p.muted)));
                  final now = DateTime.now();
                  final list = [for (final s in snap.data ?? const <Showing>[]) if (s.hasComing(now)) s];
                  // nearest cinemas first when the person's place is known
                  final pos = st.position;
                  if (pos != null) {
                    double d(Showing s) => s.lat == null ? double.infinity : km(pos.latitude, pos.longitude, s.lat!, s.lng!);
                    list.sort((a, b) => d(a).compareTo(d(b)));
                  }
                  if (list.isEmpty) {
                    final today = _day == cityToday();
                    return Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(today ? 'As sessões de hoje já começaram. Veja os próximos dias.' : 'Sem sessões nesse dia.', style: TextStyle(color: p.muted)),
                    );
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final s in list) _ShowingBlock(s, distance: pos == null || s.lat == null ? null : km(pos.latitude, pos.longitude, s.lat!, s.lng!)),
                  ]);
                },
              ),
          ]),
        ),
      ]),
    );
  }
}

class _ShowingBlock extends StatelessWidget {
  const _ShowingBlock(this.showing, {this.distance});
  final Showing showing;
  final double? distance;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = DateTime.now();
    final prices = [for (final r in showing.rooms) for (final s in r.sessions) if (!Showing.started(s, now) && s.price != null && s.price! > 0) s.price!];
    final from = prices.isEmpty ? null : prices.reduce((a, b) => a < b ? a : b);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(showing.cinema, style: bold(17, p.ink)),
        const SizedBox(height: 2),
        Text(
          [
            if (showing.address.isNotEmpty) showing.address,
            if (distance != null) distance! < 1 ? 'a ${(distance! * 1000).round()} m' : 'a ${distance!.toStringAsFixed(1).replaceAll('.', ',')} km',
          ].join(', '),
          style: TextStyle(fontSize: 13, color: p.muted),
        ),
        if (from != null) Text('A partir de ${money(from)}', style: TextStyle(fontSize: 13, height: 1.5, fontWeight: FontWeight.w600, color: p.ink)),
        for (final k in showing.byKind(now).entries) ...[
          const SizedBox(height: 10),
          if (k.key.isNotEmpty) Text(k.key, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted)),
          const SizedBox(height: 6),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in k.value)
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(72, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  foregroundColor: p.ink,
                  side: BorderSide(color: p.line),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: s.url == null ? null : () => launchUrl(Uri.parse(s.url!), mode: LaunchMode.externalApplication),
                child: Text(s.time, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
          ]),
        ],
      ]),
    );
  }
}
