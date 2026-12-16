// Benchmark of the data layer, no network: store save/load (and how long each holds the main
// isolate), merging (Collector.visible), the search filter and fold, over synthetic events.
// Compile it ahead of time (as the app runs) and run it from app/:
//   dart compile exe tool/bench_data.dart -o build/bench_data.exe && build/bench_data.exe 800
// The signatures at the end must not change when an optimization is meant to keep the results.
// ignore_for_file: avoid_print, avoid_relative_lib_imports
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:async';

import '../lib/data/event.dart';
import '../lib/data/merge.dart';
import '../lib/data/parse.dart';

const _names = [
  'Skank',
  'Paralamas do Sucesso',
  'Nenhum de Nós',
  'Engenheiros do Hawaii',
  'Vitor Ramil',
  'Humberto Gessinger',
  'Ana Carolina',
  'Djavan',
  'Caetano Veloso',
  'Gilberto Gil',
  'Marisa Monte',
  'Os Mutantes',
  'Fresno',
  'Cachorro Grande',
  'Pitty',
  'Ney Matogrosso',
  'Elba Ramalho',
  'Zeca Pagodinho',
  'Thiaguinho',
  'Ludmilla',
  'Anitta',
  'Jorge e Mateus',
  'Fábio Porchat',
  'Thiago Ventura',
  'Afonso Padilha',
  'Whindersson Nunes',
  'Orquestra Sinfônica de Porto Alegre',
  'Cirque Amar',
  'Galinha Pintadinha',
  'Mundo Bita',
  'Festa Ploc',
  'Baile da Gaiola',
  'Teatro Mágico',
  'Bale Kirov',
];
const _tails = [
  ' - Turnê 2027 | Porto Alegre',
  ' em Porto Alegre',
  ' - Ao Vivo',
  ' - Acústico',
  ' | Venda Geral',
  '',
  ' (Porto Alegre - RS)',
];
const _venues = [
  'Auditório Araújo Vianna',
  'Teatro do Bourbon Country',
  'Pepsi On Stage',
  'Opinião',
  'Teatro São Pedro',
  'Bar Ocidente',
  'Arena do Grêmio',
];
const _para =
    'Prepare-se para uma noite inesquecível com o show de abertura com Banda Local. '
    'Meia-entrada para estudantes, professores e idosos acima de 60 anos, conforme a lei. '
    'Ingresso solidário mediante doação de 1 kg de alimento não perecível na entrada. '
    'O local conta com acessibilidade para pessoas com deficiência e cadeirantes. '
    'Abertura da casa às 19h. Classificação etária 16 anos. Proibida a entrada de bebidas. ';

List<Event> makeEvents(int n, int seed) {
  final r = Random(seed);
  final base = DateTime.utc(2027, 1, 1, 12);
  final out = <Event>[];
  for (var i = 0; i < n; i++) {
    final name = _names[r.nextInt(_names.length)];
    final day = base.add(Duration(days: r.nextInt(120), hours: r.nextInt(6)));
    final site = ['sympla', 'uhuu', 'clube', 'ticketmaster', 'ingresse'][r.nextInt(5)];
    final title = '$name${_tails[r.nextInt(_tails.length)]}';
    final tickets = [
      for (final s in ['Pista', 'Plateia', 'Camarote', 'Mezanino'].take(1 + r.nextInt(4))) ...[
        Ticket('$s - Inteira', 80.0 + r.nextInt(300)),
        Ticket('$s - Meia-entrada', 40.0 + r.nextInt(150)),
        if (r.nextBool()) Ticket('$s - Solidário (+1kg de alimento)', 50.0 + r.nextInt(150)),
      ],
    ];
    final desc = List.filled(1 + r.nextInt(5), _para).join('\n');
    final d = discounts(desc, tickets);
    out.add(
      Event(
          id: '$site-$i',
          title: cleanTitle(title),
          category: 'show',
          start: day,
          image: 'https://images.example.com/$site/$i.jpg',
          description: desc,
          rules: r.nextBool() ? 'Meia-entrada conforme a lei 12.933/2013.' : null,
          venue: Venue(
            name: _venues[r.nextInt(_venues.length)],
            address: 'Av. Exemplo, ${r.nextInt(3000)}',
            city: 'Porto Alegre',
            lat: -30.0 + r.nextDouble() / 10,
            lng: -51.2 + r.nextDouble() / 10,
          ),
          tickets: tickets,
          sources: [Source(site, 'https://$site.example.com/e/$i')],
          performers: performers(title),
          detailed: true,
          fameChecked: true,
        )
        ..meia = d.meia
        ..idoso = d.idoso
        ..solidario = d.solidario
        ..pcd = d.pcd
        ..sectors = sectors(tickets)
        ..opening = openingAct(desc),
    );
  }
  return out;
}

double median(List<double> xs) {
  final s = [...xs]..sort();
  return s[s.length ~/ 2];
}

void bench(String name, int runs, void Function() fn) {
  for (var i = 0; i < 3; i++) {
    fn();
  }
  final t = <double>[];
  for (var i = 0; i < runs; i++) {
    final sw = Stopwatch()..start();
    fn();
    t.add(sw.elapsedMicroseconds / 1000);
  }
  print('${name.padRight(34)} median ${median(t).toStringAsFixed(2)} ms  (min ${t.reduce(min).toStringAsFixed(2)}, n=$runs)');
}

/// Longest time the main isolate could not run a timer while [fn] runs (what the UI would feel).
Future<(double total, double stall)> stalls(Future<void> Function() fn) async {
  var last = Stopwatch()..start();
  var worst = 0.0;
  final t = Timer.periodic(const Duration(milliseconds: 1), (_) {
    final ms = last.elapsedMicroseconds / 1000;
    if (ms > worst) worst = ms;
    last = Stopwatch()..start();
  });
  final sw = Stopwatch()..start();
  await fn();
  final total = sw.elapsedMicroseconds / 1000;
  await Future.delayed(const Duration(milliseconds: 5));
  t.cancel();
  return (total, worst);
}

Future<void> main(List<String> args) async {
  final n = args.isEmpty ? 800 : int.parse(args.first);
  final events = makeEvents(n, 42);
  final body = jsonEncode({
    'events': [for (final e in events) e.toJson()],
  });
  print('events: $n  store JSON: ${(body.length / 1024).toStringAsFixed(0)} KB');
  final f = File('${Directory.systemTemp.path}/role_bench_$pid.json');
  Future<void> saveMain() async {
    final body = jsonEncode({
      'events': [for (final e in events) e.toJson()],
    });
    await f.writeAsString(body, flush: true);
  }

  Future<void> saveIsolate() async {
    final list = events;
    final path = f.path;
    await Isolate.run(() async {
      final body = jsonEncode({
        'events': [for (final e in list) e.toJson()],
      });
      await File(path).writeAsString(body, flush: true);
    });
  }

  Future<void> loadMain() async {
    final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    [for (final e in (j['events'] as List)) Event.fromJson(Map<String, dynamic>.from(e))];
  }

  Future<void> loadIsolate() async {
    final path = f.path;
    await Isolate.run(() async {
      final j = jsonDecode(await File(path).readAsString()) as Map<String, dynamic>;
      return [for (final e in (j['events'] as List)) Event.fromJson(Map<String, dynamic>.from(e))];
    });
  }

  await saveMain();
  for (final (name, fn) in [
    ('save main', saveMain),
    ('save isolate', saveIsolate),
    ('load main', loadMain),
    ('load isolate', loadIsolate),
  ]) {
    final tot = <double>[], st = <double>[];
    for (var i = 0; i < 13; i++) {
      final (a, b) = await stalls(fn);
      if (i >= 3) {
        tot.add(a);
        st.add(b);
      }
    }
    print(
      '${name.padRight(14)} n=$n total median ${median(tot).toStringAsFixed(1)} ms, worst main-isolate stall median ${median(st).toStringAsFixed(1)} ms',
    );
  }
  f.deleteSync();

  var sink = 0;
  bench(
    'store encode (toJson+jsonEncode)',
    20,
    () => sink += jsonEncode({
      'events': [for (final e in events) e.toJson()],
    }).length,
  );
  bench('store decode (jsonDecode+fromJson)', 20, () {
    final j = jsonDecode(body) as Map<String, dynamic>;
    sink += [for (final e in (j['events'] as List)) Event.fromJson(Map<String, dynamic>.from(e))].length;
  });
  bench('dedupe (Collector.visible)', 20, () => sink += dedupe(events).length);
  // AppState.Filters._matches for a 2-word query over every event
  bench('search filter ("ana show")', 50, () {
    final words = 'ana show'.split(' ');
    sink += events.where((e) {
      final hay = fold([e.title, e.venue.name ?? '', e.venue.address ?? '', ...e.performers, 'Shows'].join(' '));
      return words.every(hay.contains);
    }).length;
  });
  final descs = [for (final e in events) e.description];
  bench('fold(description) x n', 20, () {
    for (final d in descs) {
      sink += fold(d).length;
    }
  });
  // output signatures, to check a change gives the same results
  final merged = dedupe(events);
  final sig = merged
      .map((e) => '${e.id}|${e.start.toIso8601String()}|${e.sources.map((s) => s.url).join(',')}|${e.priceFrom}|${e.rules}')
      .join('\n');
  final fixtures = [
    for (final f in ['bilheteria_event.html', 'clube_event.html', 'ticketmaster_event.html', 'sympla_page.txt', 'ingresse_search.json'])
      File('test/$f').readAsStringSync(),
  ];
  final foldSig = [...fixtures, ...descs, 'ÀÉÎÕÜ Çñ İstanbul ß 😀 Ǆ åæø ÿ'].map(fold).join('\u0000');
  print('dedupe signature ${merged.length} ${sig.hashCode}');
  print('fold signature ${foldSig.length} ${foldSig.hashCode}');
  print('sink $sink');
}
