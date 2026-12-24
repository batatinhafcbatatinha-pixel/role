import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:role/app_state.dart';
import 'package:role/data/collector.dart';
import 'package:role/data/event.dart';
import 'package:role/data/cinema.dart';
import 'package:role/data/fame.dart';
import 'package:role/data/place.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:role/format.dart' show eventWhen;
import 'package:role/data/geo.dart';
import 'package:role/data/net.dart';
import 'package:role/data/images.dart';
import 'package:role/data/pages.dart';
import 'package:role/screens/home_screen.dart' show dayGroup, ongoing;
import 'package:role/titles.dart';
import 'package:role/data/store.dart';
import 'package:role/data/merge.dart';
import 'package:role/data/parse.dart';
import 'dart:convert';

import 'package:role/data/sources/bilheteria.dart';
import 'package:role/data/sources/clube.dart';
import 'package:role/data/sources/fastix.dart';
import 'package:role/data/sources/source.dart';
import 'package:role/data/sources/ingresse.dart';
import 'package:role/data/sources/sympla.dart';
import 'package:role/data/sources/t4f.dart';
import 'package:role/data/sources/ticket360.dart';
import 'package:role/data/sources/ticketmaster.dart';
import 'package:role/data/sources/uhuu.dart';
import 'package:role/data/turbo.dart';
import 'package:role/data/update.dart';

Event ev(String title, String start, {List<Source>? sources, List<Ticket>? tickets, Venue? venue}) => Event(
      id: title,
      title: title,
      category: 'show',
      start: DateTime.parse(start),
      sources: sources,
      tickets: tickets,
      venue: venue,
      performers: performers(title),
    );

void main() {
  test('update: which version is newer', () {
    expect(newerVersion('1.1.0', '1.0.0'), true);
    expect(newerVersion('1.10.0', '1.9.2'), true);
    expect(newerVersion('1.1.0', '1.1.0'), false);
    expect(newerVersion('1.1', '1.1.0+7'), false);
    expect(newerVersion('1.0.9', '1.1.0'), false);
  });

  test('update: the latest release, and its APK in a file', () async {
    var cut = false;
    final up = Updates(MockClient.streaming((r, _) async {
      if (r.url.path.endsWith('/latest')) {
        expect(r.followRedirects, false);
        return http.StreamedResponse(const Stream.empty(), 302, headers: {'location': '$releasesUrl/tag/v1.2.0'});
      }
      expect(r.url.toString(), '$releasesUrl/download/v1.2.0/role-1.2.0.apk');
      return http.StreamedResponse(Stream.fromIterable([[1, 2], if (!cut) [3, 4]]), 200, contentLength: 4);
    }));
    expect(await up.latest(), '1.2.0');
    final dir = await Directory.systemTemp.createTemp('role');
    final seen = <double>[];
    final f = await up.download('1.2.0', dir, seen.add);
    expect(await f.readAsBytes(), [1, 2, 3, 4]);
    expect(seen, [0.5, 1]);
    cut = true;
    await expectLater(up.download('1.2.0', dir, (_) {}), throwsException);
    await dir.delete(recursive: true);
    // no release yet: GitHub sends "latest" to the list
    final none = Updates(MockClient((_) async => http.Response('', 302, headers: {'location': releasesUrl})));
    await expectLater(none.latest(), throwsException);
  });

  test('html to text', () {
    expect(htmlToText('<p>Show &amp; festa</p><p>Abertura&nbsp;20h</p>'), 'Show & festa\nAbertura 20h');
  });

  test('fold: lower case, accents off, other letters kept', () {
    expect(fold('São JOÃO à Noite: Ação, Pôr-do-sol, Über, Ñandu'), 'sao joao a noite: acao, por-do-sol, uber, nandu');
    expect(fold('Plain ASCII 123'), 'plain ascii 123');
    expect(fold('Ærø Åland ß 😀'), 'ærø åland ß 😀');
    expect(fold(null), '');
  });

  test('brl', () {
    expect(brl('a partir de R\$ 1.234,50'), 1234.5);
    expect(brl('R\$130,00'), 130);
    expect(brl('grátis'), null);
  });

  test('ticket kinds and sector names', () {
    expect(ticketKind('Pista - Meia-entrada'), 'meia');
    expect(ticketKind('Ingresso Solidário (+1kg de alimento)'), 'solidario');
    expect(ticketKind('Cadeira Idoso'), 'idoso');
    expect(ticketKind('Área PCD'), 'pcd');
    expect(ticketKind('Pista Premium - Inteira'), 'inteira');
    expect(sectorName('Pista Premium - Meia-entrada'), 'Pista Premium');
  });

  test('opening act, never the doors time', () {
    expect(openingAct('Abertura da casa: 20h00. Show de abertura: Fresno.'), 'Fresno');
    expect(openingAct('Abertura dos portões às 19h'), null);
    expect(openingAct('A abertura fica por conta da banda Tchê Garotos'), 'banda Tchê Garotos');
  });

  test('discounts from tickets and text', () {
    final d = discounts('Idosos têm 50% de desconto. Ingresso solidário mediante 1 kg de alimento não perecível. Acesso para cadeirantes.', const [
      Ticket('Pista - Inteira', 200),
      Ticket('Pista - Meia-entrada', 100),
      Ticket('Pista - Solidário', 120),
    ]);
    expect(d.meia?.price, 100);
    expect(d.idoso?.price, 100);
    expect(d.solidario?.price, 120);
    expect(d.solidario?.note, contains('1 kg'));
    expect(d.pcd, isNotNull);
    final none = discounts('Show imperdível', const [Ticket('Único', 80)]);
    expect([none.meia, none.idoso, none.solidario, none.pcd], everyElement(isNull));
  });

  test('sectors pair full and half price', () {
    final s = sectors(const [Ticket('Pista - Inteira', 200), Ticket('Pista - Meia', 100), Ticket('Camarote - Inteira', 400)]);
    expect([for (final r in s) (r.name, r.inteira, r.meia)], [('Pista', 200.0, 100.0), ('Camarote', 400.0, null)]);
  });

  test('a price for children is not the price of the sector', () {
    final s = sectors(const [
      Ticket('CEIA - INTEIRO (ACIMA DE 13 ANOS)', 715),
      Ticket('CEIA (DE 8 A 13 ANOS)', 341),
      Ticket('CEIA (CRIANÇAS DE 0 A 7 ANOS)', 0),
    ]);
    expect([for (final r in s) (r.name, r.inteira)], [
      ('CEIA (CRIANÇAS DE 0 A 7 ANOS)', 0.0),
      ('CEIA (DE 8 A 13 ANOS)', 341.0),
      ('CEIA - INTEIRO (ACIMA DE 13 ANOS)', 715.0),
    ]);
    final lots = sectors(const [Ticket('Pista - 1º lote', 80), Ticket('Pista - 2º lote', 100)]);
    expect([for (final r in lots) (r.name, r.inteira)], [('Pista', 80.0)]);
  });

  test('titles read without the poster: no date, place or shouting', () {
    final cases = <(String, String?, String)>[
      ('BOTA UM FUNK // 25.12 - SEXTA  // Cabaret Poa', 'Cabaret Poa', 'Bota um Funk'),
      ('AMNÉSIA // SÁBADO - 26.12 // CABARET POA', 'Cabaret', 'Amnésia'),
      ('INFERNINHO // SÁBADO - 30.01 // FUNK, POP e HITS // CABARET POA', 'Cabaret Poa', 'Inferninho - Funk, Pop e Hits'),
      ('BOILER NERD :: VAMPIRE NITE \u{1FA78}:: CAMAROTE OPEN BAR :: 23/01/27', null, 'Boiler Nerd - Vampire Nite - Camarote Open Bar'),
      ('Na Tábua com El Topador | 21 de janeiro | Rancho Tabacaray', 'Rancho Tabacaray', 'Na Tábua com El Topador'),
      ('Golden Night no Barco Cisne Branco em 30.01.2027', 'Barco Cisne Branco', 'Golden Night no Barco Cisne Branco'),
      ('CEIA DE NATAL 2026 - NOI GASTRONOMIA', 'NOI GASTRONOMIA - restaurante do ArtHotel', 'Ceia de Natal 2026'),
      ('LUÍSA SONZA | BRUTAL PARAÍSO TOUR', null, 'Luísa Sonza - Brutal Paraíso Tour'),
      ('CPM 22', null, 'CPM 22'),
      ('Bloco do Cosmic 2.0', null, 'Bloco do Cosmic 2.0'),
      ('DUCA LEINDECKER – LADO A | AS MAIS PEDIDAS', null, 'Duca Leindecker - Lado A - As Mais Pedidas'),
      ('Phantasy Especial: CORTIS DAY!', null, 'Phantasy Especial: Cortis Day!'),
      ('festa C.U.N.T', 'VOGUE 409', 'festa C.U.N.T'),
      ('PEDALANDO COM A EPTC', 'SEDE EPTC', 'Pedalando com a EPTC'),
      ('PITTY', null, 'Pitty'),
      ('Ceia de Natal com música ao vivo , atração será o Saxofonista Inácio Longhi.', 'Av. X, 1', 'Ceia de Natal com música ao vivo, atração será o Saxofonista Inácio Longhi'),
      ('FÁBIO JR.', null, 'Fábio Jr.'),
      ('PAGODE DO OPINIÃO com Pagode do Jailson', null, 'Pagode do Opinião com Pagode do Jailson'),
      ('2000 - a festa MTV hits! // sexta 01 de janeiro de 2027  // Cabaret Poa', 'R. Sete de Setembro, 708', '2000 - a festa MTV hits! - Cabaret Poa'),
      ('Fotografia: a Música de Tom Jobim, com Ayres Potthoff', 'Instituto Ling', 'Fotografia: a Música de Tom Jobim, com Ayres Potthoff'),
      ('Sexta', null, 'Sexta'),
    ];
    for (final (title, venue, shown) in cases) {
      expect(readableTitle(title, venue: venue), shown);
    }
  });

  test('a free ticket beside paid ones shows, unless it is not for everyone', () {
    Event with_(String ticket) => Event(id: 'a', title: 'Festa', category: 'festa', start: DateTime.utc(2099), venue: Venue(), priceFrom: 20, tickets: [Ticket(ticket, 0), const Ticket('Lote 1', 20)]);
    expect(with_('Ingresso FREE válido até as 20h').freeToo, isTrue);
    expect(with_('ENTRADA GRÁTIS ATÉ 01H30 (R\$35,00 após)').freeToo, isTrue);
    expect(with_('CEIA (CRIANÇAS DE 0 A 7 ANOS)').freeToo, isFalse);
    expect(with_('INGRESSO CONSUMIVEL: R\$100,00').freeToo, isFalse);
    expect(with_('BOLSA para VIOLÃO').freeToo, isFalse);
  });

  test('categories and unwanted events', () {
    expect(category('stand-up-comedy', 'Thiago Ventura - Novo show'), 'comedia');
    expect(category('', 'Grêmio x Inter'), 'futebol');
    expect(category('', 'ULTIMOS PECADOS DE 2026'), 'outros');
    expect(category('', 'Uma peça de Nelson Rodrigues'), 'teatro');
    expect(category('', 'Circo Tihany'), 'circo');
    expect(category('show-musica-festa', 'Skank - Turnê de Despedida'), 'show');
    expect(unwanted('cursos-e-workshops', 'Oficina'), isTrue);
    expect(unwanted('', 'Workshop de fotografia'), isTrue);
    expect(unwanted('show-musica-festa', 'Skank'), isFalse);
  });

  test('performers from titles', () {
    expect(performers('Skank - Turnê de Despedida | Porto Alegre'), ['Skank']);
    expect(performers("Guns N' Roses em Porto Alegre"), ["Guns N' Roses"]);
    expect(performers('Thiago Ventura: Novo Show'), ['Thiago Ventura']);
    expect(performers('Grêmio x Internacional'), contains('Internacional'));
  });

  test('one card per real event, with every site', () {
    final a = ev('Paula Fernandes - 30 & Poucos Anos', '2027-03-20T00:00:00Z',
        sources: [const Source('Sympla', 's')], tickets: [const Ticket('x', 1)], venue: Venue(lat: 1, lng: 1));
    final b = ev('PAULA FERNANDES 30 E POUCOS ANOS', '2027-03-20T00:30:00Z', sources: [const Source('Uhuu', 'u')]);
    final c = ev('PAULA FERNANDES 30 E POUCOS ANOS', '2027-03-21T00:30:00Z', sources: [const Source('Uhuu', 'u2')]);
    expect(sameEvent(a, b), isTrue);
    expect(sameEvent(a, c), isFalse, reason: 'another day is another show');
    final merged = dedupe([b, a, c]);
    expect(merged, hasLength(2));
    expect(merged.firstWhere((e) => e.tickets.isNotEmpty).sources.map((s) => s.site), ['Sympla', 'Uhuu']);
  });

  test('turbo-stream decoding', () {
    final d = decodeTurbo('[{"_1":2},"events",[3],{"_4":5,"_6":-5},"id","d-1","price"]');
    expect(d, {
      'events': [
        {'id': 'd-1', 'price': null}
      ]
    });
  });

  test('a real Sympla listing page gives cards', () {
    final f = File('test/sympla_page.txt');
    final d = decodeTurbo(f.readAsStringSync());
    final cards = findAll(d, (o) => o['id'] is String && RegExp(r'^[bd]-\d+$').hasMatch(o['id'] as String) && o['path'] is String);
    final events = [for (final c in cards) ?Sympla.card(c)];
    expect(events.length, greaterThan(10));
    expect(events.every((e) => e.sources.single.url.startsWith('https://')), isTrue);
    expect(events.where((e) => e.id.startsWith('bileto-')).every((e) => e.detailed), isTrue);
    expect(findAll(d, (o) => o.containsKey('totalPages')).first['total'], 331);
  });

  test('uhuu page', () {
    expect(uhuuDate('19 de Março de 2027', 'às 21:00'), DateTime.parse('2027-03-20T00:00:00Z'));
    const html = '''<meta property="og:image" content="https://img/x.jpg"><h1 class="event-title">Paula Fernandes - 30 &amp; Poucos Anos</h1> <span class="event-category">Show</span>
    <div class="event-buy-box" id="buy-box"> <div class="event-details"> <i class="icon-clock"></i> <p> <strong>19 de Março de 2027 </strong> <br> às 21:00 </p> </div>
    <div class="event-details"> <i class="icon-app-ticket"></i> <p> Ingressos a partir de <strong>R\$ 130,00</strong> em até 12x </p> </div>
    <div class="event-details"> <i class="icon-pin"></i> <div> <p> <strong id="pageEventLocal">Teatro do Bourbon Country</strong> <br> Porto Alegre/RS </p> <a href="https://www.google.com/maps/place/-30.0212278,-51.1630881" class="btn-outline">Ver</a></div></div></div>
    <div class="tabs-navigation-wrapper"></div><div class="tabs-content-item sobre active"><p>Abertura da casa: 20h00</p></div><div class="tabs-content-item beneficios"><p>Meia Entrada para idosos</p></div><div class="tabs-content-item pontos-de-venda"></div>''';
    final e = parseUhuu(html, 'https://uhuu.com/evento/rs/porto-alegre/paula-fernandes-30-poucos-anos-16930')!;
    expect(e.id, 'uhuu-16930');
    expect(e.title, 'Paula Fernandes - 30 & Poucos Anos');
    expect(e.priceFrom, 130);
    expect([e.venue.name, e.venue.city, e.venue.lat], ['Teatro do Bourbon Country', 'Porto Alegre', -30.0212278]);
    expect(e.rules, contains('idosos'));
    enrich(e);
    expect(e.idoso, isNotNull);
    expect(e.meia, isNotNull);
  });

  test('events survive the round trip to the phone file', () {
    final e = ev('Skank', '2027-01-01T23:00:00Z', tickets: [const Ticket('Pista', 100)], sources: [const Source('Sympla', 'u')]);
    enrich(e);
    final back = Event.fromJson(e.toJson());
    expect(back.toJson(), e.toJson());
  });

  test('the store file is written (in the background isolate) and read back', () async {
    final dir = await Directory.systemTemp.createTemp('role_store');
    try {
      final file = File('${dir.path}/role.json');
      final s = await Store.openFile(file);
      final e = ev('Skank', '2027-01-01T23:00:00Z', tickets: [const Ticket('Pista - Meia', 50)], sources: [const Source('Sympla', 'u')]);
      enrich(e);
      s
        ..events.add(e)
        ..fame['skank'] = {'why': 'banda'}
        ..venues['opiniao'] = [-30.0, -51.2]
        ..saved.add({'id': e.id, 'event': e.toJson()})
        ..settings['theme'] = 'dark'
        ..updatedAt = DateTime.utc(2027, 1, 1, 12);
      // calls during a write fold into one more write
      await Future.wait([s.save(), s.save(), s.save()]);
      final back = await Store.openFile(file);
      expect(back.events.single.toJson(), e.toJson());
      expect(back.fame, s.fame);
      expect(back.venues, s.venues);
      expect(back.saved.single['id'], e.id);
      expect(back.settings['theme'], 'dark');
      expect(back.updatedAt, s.updatedAt);
      expect(File('${file.path}.tmp').existsSync(), isFalse);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('events that are over leave', () {
    final past = ev('Velho', DateTime.now().subtract(const Duration(hours: 6)).toUtc().toIso8601String());
    final now = ev('Agora', DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String());
    expect(past.isOver, isTrue);
    expect(now.isOver, isFalse, reason: 'started an hour ago: still on');
  });

  test('a real Clube do Ingresso page', () {
    const url = 'https://www.clubedoingresso.com/evento/thesymphonyofexpedition33-portoalegre';
    final e = parseClube(File('test/clube_event.html').readAsStringSync(), url)!;
    expect(e.id, 'clube-thesymphonyofexpedition33-portoalegre');
    expect(e.title, 'The Symphony of Expedition 33');
    expect(e.start, DateTime.parse('2027-01-29T20:00:00-03:00'));
    expect([e.venue.name, e.venue.city], ['Teatro AMRIGS', 'Porto Alegre']);
    expect(e.venue.address, contains('Ipiranga'));
    expect(e.image, startsWith('https://'));
    expect(e.tickets.length, greaterThan(10));
    expect(e.description, contains('Expedition 33'));
    enrich(e);
    expect(e.priceFrom, 95);
    final p2 = e.sectors.firstWhere((s) => s.name == 'Plateia 2');
    expect([p2.inteira, p2.meia], [260.0, 130.0]);
    expect(e.meia, isNotNull);
    final other = File('test/clube_event.html').readAsStringSync().replaceAll('Porto Alegre, RS', 'Pelotas, RS');
    expect(parseClube(other, url), isNull, reason: 'only Porto Alegre');
  });

  test('Ingresse search: Porto Alegre only, one card per session', () {
    final hits = (jsonDecode(File('test/ingresse_search.json').readAsStringSync())['data']['hits'] as List)
        .map((h) => h['_source'] as Map)
        .toList();
    final poa = ingresseEvents(hits[0]);
    expect(poa, isNotEmpty);
    final e = poa.first;
    expect(e.id, startsWith('ingresse-'));
    expect(e.venue.located, isTrue);
    expect(e.image, startsWith('https://'));
    expect(e.sources.single.url, startsWith('https://www.ingresse.com/'));
    expect(ingresseEvents(hits[2]), isEmpty, reason: 'other city');
  });

  group('Ticketmaster', () {
    test('home cards', () {
      final cards = tmCards(File('test/ticketmaster_home.txt').readAsStringSync());
      expect(cards.first.slug, 'maria-rita-poa');
      expect(cards.first.title, 'Maria Rita: Redescobrir Vol. 2 - Porto Alegre');
      expect(cards.first.image, startsWith('https://cdn.getcrowder.com/'));
    });

    test('a Porto Alegre event page: day known, hour not', () {
      final list = parseTicketmaster(File('test/ticketmaster_event.html').readAsStringSync(), 'maria-rita-poa');
      expect(list, hasLength(1));
      final e = list.single;
      expect(e.title, 'Maria Rita: Redescobrir Vol. 2');
      expect(e.venue.name, contains('Vianna'));
      expect(e.start, DateTime.parse('2026-12-19T21:00:00-03:00'));
      expect(e.timeKnown, isFalse);
    });

    test('a tour keeps only its Porto Alegre dates', () {
      const tour = '<script type="application/ld+json">{"location":{"address":{"addressLocality":null},"@type":"Place","name":"Múltiplas"},'
          '"@type":"Event","name":"Banda X: Turnê","description":"Múltiplas datas"}</script>'
          '<p>06/03 · Arena Opus</p><p>20/03 · Auditório Araújo Vianna</p><p>21/03 · Pepsi On Stage</p>';
      final list = parseTicketmaster(tour, 'banda-x');
      expect([for (final e in list) e.venue.name], ['Auditório Araújo Vianna', 'Pepsi On Stage']);
      expect(list.map((e) => e.id).toSet(), hasLength(2));
    });

    test('a twin with a real hour fixes the day-only one', () {
      final tm = ev('Maria Rita: Redescobrir Vol. 2', '2026-12-20T00:00:00Z', sources: [const Source('Ticketmaster', 't')])..timeKnown = false;
      final other = ev('Maria Rita - Redescobrir Vol. 2', '2026-12-19T23:30:00Z', sources: [const Source('Sympla', 's')], tickets: [const Ticket('x', 1)]);
      final merged = dedupe([tm, other]);
      expect(merged, hasLength(1));
      expect(merged.single.timeKnown, isTrue);
      expect(merged.single.sources, hasLength(2));
    });
  });

  test('Fastix rows: Porto Alegre only, local time, cover image', () {
    final row = {
      'id': 'abc',
      'name': 'Banda Y em Porto Alegre',
      'slug': 'banda-y-poa',
      'start_date': '2027-09-15T21:00:00',
      'end_date': null,
      'description': '<p>Show <strong>único</strong>. Meia-entrada para estudantes.</p>',
      'cover_mobile': 'x-blob.jpeg',
      'canceled_at': null,
      'venue': {'city': 'Porto Alegre', 'state': 'RS', 'name': 'Opinião', 'formatted_address': 'R. José do Patrocínio, 834', 'latitude': '-30.04', 'longitude': '-51.22'},
    };
    final e = fastixEvent(row)!;
    expect(e.title, 'Banda Y');
    expect(e.start, DateTime.parse('2027-09-16T00:00:00Z'));
    expect(e.image, 'https://api.fastix.com.br/storage/v1/object/public/images/x-blob.jpeg');
    expect(e.venue.located, isTrue);
    expect(e.sources.single.url, 'https://fastix.com.br/events/banda-y-poa');
    expect(fastixEvent({...row, 'venue': {...row['venue'] as Map, 'city': 'Caxias do Sul'}}), isNull);
    expect(fastixEvent({...row, 'canceled_at': '2027-01-01'}), isNull);
  });

  test('Ticket360: city list and event page', () {
    expect(t360Links(File('test/ticket360_city.html').readAsStringSync()), ['https://www.ticket360.com.br/evento/706/ingressos-para-reveillon-no-cupim-bar/composto']);
    const url = 'https://www.ticket360.com.br/evento/34466/ingressos-para-lauana-prado-e-murilo-huff';
    final page = File('test/ticket360_event.html').readAsStringSync();
    expect(parseTicket360(page, url), isNull, reason: 'São Paulo');
    final e = parseTicket360(page.replaceAll('"addressLocality":"São Paulo"', '"addressLocality":"Porto Alegre"'), url)!;
    expect(e.id, 'ticket360-34466');
    expect(e.title, 'Lauana Prado e Murilo Huff');
    expect(e.start, DateTime.parse('2027-01-29T20:00:00-03:00'));
    expect(e.timeKnown, isTrue);
    expect(e.priceFrom, 72);
    expect(e.performers, ['Lauana Prado', 'Murilo Huff']);
    expect(e.category, 'show');
    expect(e.venue.located, isTrue);
    expect(e.image, endsWith('.webp'));
  });

  test('Bilheteria Digital: Porto Alegre cards and an event page', () {
    final links = bilheteriaLinks(File('test/bilheteria_rs.html').readAsStringSync());
    expect(links, contains('/placebo-porto-alegre-28-de-fevereiro'));
    expect(links, isNot(contains('/carnaval-fora-de-epoca-de-uruguaiana-2027')));
    const url = 'https://www.bilheteriadigital.com/placebo-porto-alegre-28-de-fevereiro';
    final e = parseBilheteria(File('test/bilheteria_event.html').readAsStringSync(), url)!;
    expect(e.title, 'PLACEBO');
    expect(e.start, DateTime.parse('2027-02-28T20:00:00-03:00'));
    expect(e.timeKnown, isTrue);
    expect(e.venue.name, 'Auditório Araújo Vianna');
    expect(e.venue.address, startsWith('Av. Osvaldo Aranha'));
    expect(e.tickets.firstWhere((t) => t.name == 'Plateia Gold').price, 788, reason: 'general sale replaces presale');
    expect(e.image, contains('bilheteriadigital'));
    enrich(e);
    expect(e.priceFrom, 219);
    expect(e.meia, isNotNull);
    expect(e.idoso, isNotNull);
    expect(e.pcd, isNotNull);
  });

  test('Ticket for Fun: embedded events, Porto Alegre only', () {
    final home = File('test/t4f_home.html').readAsStringSync();
    expect(t4fEvents(home), isEmpty, reason: 'all in São Paulo');
    final poa = home.replaceFirst('"location":"São Paulo, SP"', '"location":"Porto Alegre, RS"');
    final list = t4fEvents(poa);
    expect(list, hasLength(1));
    final e = list.single;
    expect(e.title, 'Laura Pausini');
    expect(e.start, DateTime.parse('2027-02-27T18:45:00-03:00'));
    expect(e.sources.single.url, 'https://www.ticketsforfun.com.br/evento/laura-pausini');
    expect(e.image, startsWith('https://'));
  });

  test('two listings of one site are two events', () {
    Event at(String title, String start, String venue, String url, {String site = 'Sympla'}) => ev(title, start, sources: [Source(site, url)], venue: Venue(name: venue));
    final dinners = [
      at('CEIA DE NATAL 2026 - NOI GASTRONOMIA', '2099-12-24T23:00:00Z', 'NOI', 'a'),
      at('Ceia de Natal 2026 - Guapo Gastronomia', '2099-12-24T23:00:00Z', 'Guapo', 'b'),
      at('Sessão de Férias - Cúpula 10h', '2099-12-24T13:00:00Z', 'Planetário', 'c'),
      at('Sessão de Férias - Cúpula 11h', '2099-12-24T14:00:00Z', 'Planetário', 'd'),
    ];
    expect(dedupe(dinners), hasLength(4));
    final twice = [at('Mostra', '2099-12-24T13:00:00Z', 'Casa', 'a'), at('Mostra', '2099-12-24T13:00:00Z', 'Casa', 'b')];
    expect(dedupe(twice), hasLength(1));
    // the other site's copy joins one dinner, not both
    final copy = at('Ceia de Natal - NOI Gastronomia', '2099-12-24T23:00:00Z', 'NOI', 'e', site: 'Uhuu');
    expect(dedupe([...dinners, copy]), hasLength(4));
  });

  test('merging leaves the stored events as they were', () {
    final a = ev('Skank - Turnê', '2027-03-20T23:00:00Z', sources: [const Source('Sympla', 's')], tickets: [const Ticket('x', 1)]);
    final b = ev('SKANK TURNÊ', '2027-03-20T23:30:00Z', sources: [const Source('Uhuu', 'u')]);
    final merged = dedupe([a, b]);
    expect(merged.single.sources, hasLength(2));
    expect(a.sources, hasLength(1), reason: 'the stored copy is not touched');
  });

  test('Bilheteria Digital: date written out, show hour over doors', () {
    const page = '<title>Bilheteria Digital | Ingressos EUROPE - PORTO ALEGRE</title><div class="conteudo-longo-texto">EUROPE – PORTO ALEGRE<br /><br />'
        '📅 Data: 13 de abril de 2027 (terça-feira)<br />🎤 Horário do show: 22:00 (Europe)<br />🚪 Abertura da casa: 19:00<br />'
        '📍 Local: Auditório Araújo Vianna<br />Endereço: Av. Osvaldo Aranha, nº 685 – Porto Alegre/RS<br />♿ Área PCD: Sim</div>';
    final e = parseBilheteria(page, 'https://www.bilheteriadigital.com/europe-2027-porto-alegre-13-de-abril')!;
    expect(e.title, 'EUROPE');
    expect(e.start, DateTime.parse('2027-04-13T22:00:00-03:00'));
    expect(e.venue.name, 'Auditório Araújo Vianna');
  });

  test('fame kept with older rules is asked again', () async {
    final store = Store.memory()..fame['dom quixote'] = {'why': '9000 visitas/dia', 'at': DateTime.now().millisecondsSinceEpoch};
    // an older answer (no version) is not used: with no network the lookup ends with no answer
    final why = await Fame(Net(MockClient((_) async => http.Response('', 404))), store).why('Dom Quixote').catchError((_) => null);
    expect(why, isNull);
  });

  test('search: every word, no accents, title, venue, performer or kind', () {
    final a = ev('Thiago Ventura: Novo Show', '2030-01-01T23:00:00Z', venue: Venue(name: 'Teatro do Bourbon Country'))..category = 'comedia';
    final b = ev('Grêmio x Internacional', '2030-01-02T23:00:00Z', venue: Venue(name: 'Arena do Grêmio'))..category = 'futebol';
    final st = AppState(Store.memory()..events.addAll([a, b]));
    List<String> find(String q) {
      st.search(q);
      return [for (final e in st.visible) e.title];
    }

    expect(find('gremio'), ['Grêmio x Internacional']);
    expect(find('THIAGO  bourbon'), ['Thiago Ventura: Novo Show']);
    expect(find('comédia'), ['Thiago Ventura: Novo Show'], reason: 'kind name');
    expect(find('arena inter'), ['Grêmio x Internacional']);
    expect(find('skank'), isEmpty);
    expect(find(''), hasLength(2));
  });

  test('a host that answers 429 is left alone for the time it asks', () async {
    var calls = 0;
    final net = Net(MockClient((r) async {
      calls++;
      return http.Response('slow down', 429, headers: {'retry-after': '120'});
    }));
    await expectLater(net.text('https://event-page.svc.sympla.com.br/a'), throwsException);
    expect(calls, 1, reason: 'no retries on 429');
    await expectLater(net.text('https://event-page.svc.sympla.com.br/b'), throwsException);
    expect(calls, 1, reason: 'the next call fails without asking');
    expect(net.cooling['event-page.svc.sympla.com.br']!.difference(DateTime.now()).inSeconds, greaterThan(100));
    // other hosts still answer
    final ok = Net(MockClient((r) async => r.url.host == 'a.com' ? http.Response('x', 429) : http.Response('fine', 200)));
    await expectLater(ok.text('https://a.com/'), throwsException);
    expect(await ok.text('https://b.com/'), 'fine');
  });

  test('a fame lookup that fails is not remembered', () async {
    final store = Store.memory();
    final net = Net(MockClient((r) async => http.Response('', 429)));
    await expectLater(Fame(net, store).why('Pitty'), throwsException);
    expect(store.fame, isEmpty);
  });

  test('a venue search that fails is not remembered', () async {
    final store = Store.memory();
    final v = Venue(name: 'Teatro Novo');
    await Geo(Net(MockClient((r) async => http.Response('', 503))), store).locate(v);
    expect(v.located, isFalse);
    expect(store.venues.containsKey('teatro novo'), isFalse);
    await Geo(Net(MockClient((r) async => http.Response('[{"lat":"-30.1","lon":"-51.2"}]', 200))), store).locate(v);
    expect(v.lat, -30.1);
    expect(store.venues['teatro novo'], [-30.1, -51.2]);
  });

  test('Ticket for Fun: category pages come from the home links', () {
    const home = '{"section":{"title":"Música","href":"/categorias/[slug]","hrefAs":"/categorias/nBMr7EMxcV7BRnHP"}},'
        '{"hrefAs":"/categorias/d2Amop6a6hmF-PKk"},{"hrefAs":"/categorias/nBMr7EMxcV7BRnHP"}';
    expect(t4fCategories(home), ['/categorias/nBMr7EMxcV7BRnHP', '/categorias/d2Amop6a6hmF-PKk']);
  });

  test('Ingresse: walks the search 20 at a time', () async {
    final offsets = <String>[];
    Map hit(int i) => {'_source': {'id': i, 'title': 'Show $i', 'slug': 's$i', 'place': {'city': 'Porto Alegre'}, 'sessions': [{'id': i, 'dateTime': '2099-01-01T20:00:00-03:00'}]}};
    final net = Net(MockClient((r) async {
      final o = int.parse(r.url.queryParameters['offset'] ?? '0');
      offsets.add('$o');
      final hits = o == 0 ? List.generate(20, hit) : o == 20 ? [hit(20)] : [];
      return http.Response(jsonEncode({'data': {'hits': hits}}), 200);
    }));
    final all = [await for (final b in Ingresse().list(net)) ...b];
    expect(all, hasLength(21));
    expect(offsets, ['0', '20']);
  });

  test('Sympla Bileto: date out of the title, a show unless the title says otherwise', () {
    Event card(String title) => Sympla.card({'id': 'b-1', 'title': title, 'path': 'https://bileto.sympla.com.br/event/1', 'startsAt': 1805587200})!;
    expect(card('PITTY - 20/03/27').title, 'PITTY');
    expect(card('PITTY - 20/03/27').category, 'show');
    expect(card('BROCASITO EM PORTO ALEGRE - 19/03/2027').title, 'BROCASITO EM PORTO ALEGRE');
    expect(card('Thiago Ventura: stand-up - 01/02/27').category, 'comedia');
    expect(Sympla.card({'id': 'd-1', 'title': 'Feira de Natal', 'path': 'https://www.sympla.com.br/e/1', 'startsAt': 1805587200})!.category, 'outros');
  });

  test('fame: news count only for names of two words or more', () async {
    final asked = <String>[];
    final net = Net(MockClient((r) async {
      asked.add(r.url.host);
      return switch (r.url.host) {
        'api.deezer.com' => http.Response('{"data":[]}', 200),
        'pt.wikipedia.org' => http.Response(jsonEncode({'query': {'pages': {'1': {'title': r.url.queryParameters['gsrsearch'], 'index': 1, 'pageprops': {}, 'description': 'banda brasileira'}}}}), 200),
        'news.google.com' => http.Response('<item></item>' * 50, 200),
        _ => http.Response('', 404),
      };
    }));
    expect(await Fame(net, Store.memory()).why('Batida'), isNull);
    expect(asked, isNot(contains('news.google.com')));
    expect(await Fame(net, Store.memory()).why('Banda Nova'), '50 notícias em 30 dias');
  });

  // fans, Deezer genre, Wikipedia categories and readers: as measured on 24/12/2026
  Net fameSites(Map<String, (int, int, List<String>, int)> known, [List<String>? asked]) => Net(MockClient((r) async {
        asked?.add(r.url.host);
        final q = r.url.queryParameters['q'] ?? r.url.queryParameters['gsrsearch'];
        final i = known.keys.toList().indexWhere((n) => n.toLowerCase() == q?.toLowerCase());
        http.Response json(Object o) => http.Response.bytes(utf8.encode(jsonEncode(o)), 200);
        if (r.url.path.startsWith('/artist/')) return json({'data': [{'genre_id': known.values.elementAt(int.parse(r.url.pathSegments[1])).$2}]});
        if (r.url.host == 'api.deezer.com') return json({'data': [if (i >= 0) {'id': i, 'name': known.keys.elementAt(i), 'nb_fan': known.values.elementAt(i).$1}]});
        if (r.url.host == 'pt.wikipedia.org') {
          if (i < 0 || known.values.elementAt(i).$3.isEmpty) return json({});
          final a = known.values.elementAt(i);
          return json({'query': {'pages': {'1': {'title': known.keys.elementAt(i), 'index': 1, 'categories': [for (final c in a.$3) {'title': 'Categoria:$c'}], 'pageviews': {'d': a.$4}}}}});
        }
        return http.Response('', 404);
      }));

  test('fame: each act against its genre, and from the state with less', () async {
    addTearDown(() => place = portoAlegre);
    final net = fameSites({
      'Angra': (273616, 464, ['Bandas de power metal do Brasil'], 173),
      'Pop Mediano': (120000, 132, [], 0),
      'Metal Mediano': (120000, 464, [], 0),
      'Os Serranos': (70412, 466, ['Bandas de música regionalista gaúcha'], 18),
      'TNT': (12151, 152, ['Bandas de Porto Alegre'], 27),
      'Dazaranha': (30530, 78, ['Bandas de Santa Catarina'], 9),
      'Banda Paulistana': (12151, 152, ['Bandas do estado de São Paulo'], 27),
    });
    Future<bool> famous(String n) async => await Fame(net, Store.memory()).why(n) != null;
    expect(await famous('ANGRA'), true);
    expect(await famous('Pop Mediano'), false);
    expect(await famous('Metal Mediano'), true);
    expect(await famous('Os Serranos'), true);
    expect(await famous('TNT'), true);
    expect(await famous('Dazaranha'), false);
    place = const City('Florianópolis', 'SC', -27.6, -48.5);
    expect(await famous('Dazaranha'), true);
    expect(await famous('TNT'), false);
    place = const City('São Paulo', 'SP', -23.5, -46.6);
    expect(await famous('Banda Paulistana'), false, reason: 'a bigger scene asks for more');
  });

  test('fame: comedy against comedy, and a play is not the singer of that name', () async {
    final net = fameSites({
      'Afonso Padilha': (3894, 0, [], 0),
      'Thiago Ventura': (900, 0, ['Humoristas de stand-up do Brasil'], 11),
      'Aurora': (571973, 132, ['Cantoras da Noruega'], 300),
    });
    final fame = Fame(net, Store.memory());
    expect(await fame.why('Afonso Padilha', category: 'comedia'), isNotNull);
    expect(await fame.why('Afonso Padilha'), isNull, reason: 'as music, few fans');
    expect(await fame.why('Thiago Ventura', category: 'comedia'), isNotNull);
    expect(await fame.why('Aurora', category: 'teatro'), isNull);
    expect(await fame.why('Aurora'), isNotNull);
  });

  test('fame: what was found is kept, and judged again in another city', () async {
    addTearDown(() => place = portoAlegre);
    final asked = <String>[];
    final store = Store.memory();
    final fame = Fame(fameSites({'TNT': (12151, 152, ['Bandas de Porto Alegre'], 27)}, asked), store);
    expect(await fame.why('TNT'), isNotNull);
    final n = asked.length;
    expect(await fame.why('TNT'), isNotNull);
    expect(asked, hasLength(n));
    place = const City('Belém', 'PA', -1.45, -48.5);
    expect(await fame.why('TNT'), isNull);
  });

  test('fame: with no article, the news say who is from here', () async {
    final net = Net(MockClient((r) async {
      final q = r.url.queryParameters['q'] ?? '';
      if (r.url.host == 'news.google.com') {
        final here = q.contains('Rio Grande do Sul');
        return http.Response('<item>' * (q.contains('Vera Loca') ? (here ? 11 : 15) : (here ? 11 : 77)), 200);
      }
      if (r.url.path == '/search/artist') return http.Response(jsonEncode({'data': [{'id': 1, 'name': q, 'nb_fan': 9719}, {'id': 2, 'name': '$q G3', 'nb_fan': 500000}]}), 200);
      return http.Response('{}', 200);
    }));
    final fame = Fame(net, Store.memory());
    expect(await fame.why('Vera Loca'), isNotNull);
    expect(await fame.why('Banda Vizinha'), isNull);
    expect(await fame.why('Oficina', category: 'outros'), isNull);
    final comedy = Fame(Net(MockClient((r) async => http.Response(r.url.host == 'news.google.com' && !r.url.query.contains('Porto') ? '<item>' * 50 : '{}', 200))), Store.memory());
    expect(await comedy.why('Guri de Uruguaiana', category: 'comedia'), isNotNull);
    expect(await comedy.why('Aos Trancos e Barrancos', category: 'comedia'), isNull);
  });

  test('fame: a first name alone is the big act only in a show', () async {
    final net = Net(MockClient((r) async => http.Response(r.url.path == '/search/artist' ? '{"data":[{"id":1,"name":"Tarja Turunen","nb_fan":177198}]}' : '{}', 200)));
    final fame = Fame(net, Store.memory());
    expect(await fame.quick('TARJA'), isNotNull);
    expect(await fame.quick('TARJA', category: 'outros'), isNull);
  });

  test('fame: looked up as each site answers, not after the last one', () async {
    Event show(String id, String title) => Event(id: id, title: title, category: 'show', start: DateTime.utc(2099), venue: Venue(lat: 1, lng: 1), detailed: true);
    final store = Store.memory();
    final slow = _Slow('y', [show('y-1', 'Banda Enorme Dois')]);
    final c = Collector(store,
        net: fameSites({'Banda Enorme Um': (900000, 152, [], 0), 'Banda Enorme Dois': (900000, 152, [], 0)}), sources: [_OneShot('x', [show('x-1', 'Banda Enorme Um')]), slow]);
    final done = c.refresh(() {});
    for (var i = 0; i < 100 && !store.events.any((e) => e.famous); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect([for (final e in store.events) (e.id, e.famous)], [('x-1', true)], reason: 'the other site has not answered yet');
    slow.go.complete();
    await done;
    expect(store.events.every((e) => e.famous && e.fameChecked), true);
  });

  test('fame: from here', () {
    const pa = City('Belém', 'PA', 0, 0), ms = City('Campo Grande', 'MS', 0, 0), mt = City('Cuiabá', 'MT', 0, 0);
    expect(fromHere('bandas do para', pa), true);
    expect(fromHere('musicas para criancas', pa), false);
    expect(fromHere('cantores de mato grosso do sul', mt), false);
    expect(fromHere('cantores de mato grosso do sul', ms), true);
    expect(fromHere('bandas de musica regionalista gaucha', portoAlegre), true);
  });

  test('other acts of the bill', () {
    expect(alsoBilled('SUMMER REGGAE | THE WAILERS + PATO BANTON'), ['THE WAILERS', 'PATO BANTON']);
    expect(alsoBilled('COMO NOSSOS PAIS | Rê Adegas interpreta ELIS REGINA'), isEmpty);
    expect(alsoBilled('PITTY'), isEmpty);
    expect(alsoBilled('A DOCE BÁRBARA | MARIA BETHÂNIA E TRIO | ANTÔNIO CARLOS FALCÃO'), isEmpty);
    expect(alsoBilled('Os BEATNIKS Tocando: The Beatles e Paul McCartney.'), isEmpty);
  });

  test('a listing that gives everything replaces the kept event, keeping its fame', () async {
    final store = Store.memory();
    final old = Event(id: 'x-1', title: 'PITTY - 20/03/27', category: 'outros', start: DateTime.utc(2099), venue: Venue(), detailed: true)
      ..famous = true
      ..famousName = 'Pitty'
      ..fameChecked = true;
    store.events.add(old);
    store.settings['fameVersion'] = Fame.version;
    final fresh = Event(id: 'x-1', title: 'PITTY', category: 'show', start: DateTime.utc(2099), venue: Venue(), detailed: true, sources: [Source('X', 'https://x')]);
    final c = Collector(store, net: Net(MockClient((_) async => http.Response('', 404))), sources: [_OneShot('x', [fresh])]);
    await c.refresh(() {});
    expect(store.events.single.title, 'PITTY');
    expect(store.events.single.category, 'show');
    expect(store.events.single.famousName, 'Pitty');
  });

  test('an event its details turn down is not asked again on the next refresh', () async {
    final store = Store.memory();
    final site = _Refuses();
    final c = Collector(store, net: Net(MockClient((_) async => http.Response('', 404))), sources: [site]);
    await c.refresh(() {});
    await c.refresh(() {});
    expect(store.events, isEmpty);
    expect(site.asked, 1);
  });

  test('an end years after the start is a placeholder, not a date', () {
    final placeholder = Event(id: 'a', title: 'Orquestra', category: 'show', start: DateTime.utc(2024, 9, 22), end: DateTime.fromMillisecondsSinceEpoch(70660592100 * 1000, isUtc: true), venue: Venue());
    expect(placeholder.isOver, isTrue);
    final season = Event(id: 'b', title: 'Museu', category: 'outros', start: DateTime.now().subtract(const Duration(days: 20)), end: DateTime.now().add(const Duration(days: 14)), venue: Venue());
    expect(season.isOver, isFalse);
    final party = Event(id: 'c', title: 'Festa', category: 'show', start: DateTime.now().subtract(const Duration(days: 46)), end: DateTime.now().add(const Duration(days: 15)), venue: Venue());
    expect(party.isOver, isTrue, reason: 'a show does not last two months');
    final fest = Event(id: 'd', title: 'Festival', category: 'show', start: DateTime.now().subtract(const Duration(days: 1)), end: DateTime.now().add(const Duration(days: 2)), venue: Venue());
    expect(fest.isOver, isFalse);
  });

  test('something running for months is not shown', () {
    final now = DateTime.now();
    Event at(String id, int startDays, int endDays) =>
        Event(id: id, title: id, category: 'outros', start: now.add(Duration(days: startDays)), end: now.add(Duration(days: endDays)), venue: Venue());
    final store = Store.memory()..events.addAll([at('membership', -140, 16), at('museum', -24, 14), at('show', 3, 3)]);
    expect([for (final e in Collector(store).visible()) e.id], ['museum', 'show']);
  });

  group('any city', () {
    tearDown(() => place = portoAlegre);

    test('slug, zone and search', () {
      const sjc = City('São José dos Campos', 'SP', -23.18, -45.88);
      expect(sjc.slug, 'sao-jose-dos-campos');
      expect(const City('Manaus', 'AM', -3.1, -60.0, offset: -4).tz, '-04:00');
      expect(portoAlegre.tz, '-03:00');
      final all = [portoAlegre, sjc, const City('São Paulo', 'SP', -23.55, -46.63, capital: true), const City('Pelotas', 'RS', -31.77, -52.34)];
      expect(searchCities(all, 'sao paulo').first.name, 'São Paulo');
      expect(searchCities(all, 'jose sp').single.name, 'São José dos Campos');
      expect([for (final c in searchCities(all, '')) c.name], ['Porto Alegre', 'São Paulo'], reason: 'capitals when nothing is typed');
      expect(nearestCity(all, -31.7, -52.3).name, 'Pelotas');
    });

    test('the bundled list has every municipality', () {
      final all = parseCities(File('assets/cidades.json').readAsStringSync());
      expect(all.length, greaterThan(5500));
      expect(all.where((c) => c.capital), hasLength(27));
      expect(all.firstWhere((c) => c.name == 'Rio Branco').offset, -5);
    });

    test('sources read the chosen city', () async {
      place = const City('São Paulo', 'SP', -23.55, -46.63, capital: true);
      final asked = <Uri>[];
      final net = Net(MockClient((r) async {
        asked.add(r.url);
        return http.Response(jsonEncode({'data': {'hits': [
          {'_source': {'id': 1, 'title': 'Show SP', 'slug': 's', 'place': {'city': 'São Paulo'}, 'sessions': [{'id': 1, 'dateTime': '2099-01-01T20:00:00-03:00'}]}},
          {'_source': {'id': 2, 'title': 'Show POA', 'slug': 'p', 'place': {'city': 'Porto Alegre'}, 'sessions': [{'id': 2, 'dateTime': '2099-01-01T20:00:00-03:00'}]}},
        ]}}), 200, headers: {'content-type': 'application/json; charset=utf-8'});
      }));
      final got = [await for (final b in Ingresse().list(net)) ...b];
      expect(asked.first.queryParameters['state'], 'SP');
      expect([for (final e in got) e.title], ['Show SP']);
      expect(got.single.venue.city, 'São Paulo');
      expect(performers('Skank em São Paulo'), ['Skank']);
      expect(otherCity('jota-quest-sao-paulo'), isFalse);
      expect(otherCity('maria-rita-poa'), isTrue);
      place = const City('Curitiba', 'PR', -25.4, -49.3, capital: true);
      expect(cleanTitle('Kid Abelha - Curitiba - 17/04/2027 - Venda Geral'), 'Kid Abelha');
      expect(cleanTitle('TRANQUILO APRESENTA YOÙN - CURITIBA (PR)'), 'TRANQUILO APRESENTA YOÙN');
      expect(cleanTitle('CLUBE DOS CANALHAS CURITIBA - PR'), 'CLUBE DOS CANALHAS');
      expect(cleanTitle('INVASÃO ALIEN (CURITIBA)'), 'INVASÃO ALIEN');
      expect(cleanTitle('Show (Curitiba/PR)'), 'Show');
      expect(cleanTitle('Orquestra Sinfônica de Curitiba'), 'Orquestra Sinfônica de Curitiba');
      place = portoAlegre;
      expect(cleanTitle('Skank em Porto Alegre'), 'Skank');
    });
  });

  test('something running since an earlier day shows its end', () async {
    await initializeDateFormatting('pt_BR');
    final now = DateTime.now();
    final course = ev('Curso', now.subtract(const Duration(days: 40)).toIso8601String())
      ..category = 'outros'
      ..end = now.add(const Duration(days: 2));
    expect(eventWhen(course), startsWith('Até '));
    final show = ev('Show', now.add(const Duration(days: 3)).toIso8601String());
    expect(eventWhen(show), isNot(startsWith('Até')));
  });

  test('cinema: sessions by kind, past ones hidden', () {
    final json = [
      {
        'date': '2026-12-17',
        'theaters': [
          {
            'name': 'Cine X', 'address': 'Av. Ipiranga', 'number': '100', 'neighborhood': 'Centro',
            'geolocation': {'lat': -30.0, 'lng': -51.2},
            'rooms': [
              {'name': 'Sala 1', 'sessions': [
                {'time': '22:00', 'price': 34.2, 'siteURL': 'https://checkout/1', 'realDate': {'localDate': '2026-12-17T22:00:00-03:00'},
                  'types': [{'name': 'Normal', 'display': false}, {'name': 'Dublado', 'display': true}]},
                {'time': '15:20', 'price': 30.0, 'siteURL': 'https://checkout/2', 'realDate': {'localDate': '2026-12-17T15:20:00-03:00'},
                  'types': [{'name': 'Normal', 'display': false}, {'name': 'Dublado', 'display': true}]},
                {'time': '00:01', 'price': 30.0, 'siteURL': 'https://checkout/3', 'date': {'localDate': '2026-12-17T00:01:00-03:00'}, 'realDate': {'localDate': '2026-12-18T00:01:00-03:00'},
                  'types': [{'name': 'Legendado', 'display': true}, {'name': '3D', 'display': true}]},
              ]},
            ],
          },
        ],
      },
    ];
    expect(
      cleanSynopsis('Este filme possui aplicativo de acessibilidade. Baixe o App em: \n\nAndroid: https://play.google.com/x\niOS: https://apps.apple.com/y\n\nSinopse: Um horticultor silencioso.'),
      'Um horticultor silencioso.',
    );
    expect(cleanSynopsis('Um filme.\n\nOutro parágrafo.'), 'Um filme.\n\nOutro parágrafo.');
    final s = parseShowings(json).single;
    expect(s.address, 'Av. Ipiranga, 100 – Centro');
    final noon = DateTime.parse('2026-12-17T12:00:00-03:00');
    expect({for (final e in s.byKind(noon).entries) e.key: [for (final x in e.value) x.time]}, {
      'Dublado': ['15:20', '22:00'],
      'Legendado, 3D': ['00:01'],
    });
    final night = DateTime.parse('2026-12-17T23:00:00-03:00');
    expect([for (final x in s.byKind(night).values.expand((l) => l)) x.time], ['00:01'], reason: 'the 00:01 session is past midnight');
    expect(s.hasComing(DateTime.parse('2026-12-18T01:00:00-03:00')), isFalse);
    expect(comingDays(['2026-12-16', '2026-12-17', '2026-12-18'], DateTime.parse('2026-12-17T10:00:00-03:00')), ['2026-12-17', '2026-12-18']);
  });

  group('pages already read', () {
    Event at(String id, Duration ahead) => Event(id: id, title: 'Show $id', category: 'show', start: DateTime.now().add(ahead));

    test('a page is read again only when it may have changed', () {
      final now = DateTime.now();
      final m = PageMemory()
        ..read('longe', [at('a', const Duration(days: 40))], now)
        ..read('perto', [at('b', const Duration(days: 2))], now)
        ..read('outra-cidade', [], now);
      final kept = PageMemory.fromJson(jsonDecode(jsonEncode(m.toJson())));
      DateTime later(int d) => now.add(Duration(days: d));
      expect(kept.fresh('longe', (_) => true, later(1)), ['a']);
      expect(kept.fresh('longe', (_) => true, later(3)), isNull);
      expect(kept.fresh('longe', (_) => false, later(1)), isNull, reason: 'its event is no longer kept');
      expect(kept.fresh('perto', (_) => true, later(1)), isNull, reason: 'near: prices and sold out matter');
      expect(kept.fresh('outra-cidade', (_) => true, later(6)), isEmpty);
      expect(kept.fresh('outra-cidade', (_) => true, later(7)), isNull);
      expect(kept.fresh('nunca-lida', (_) => true), isNull);
      kept.prune(later(31));
      expect(kept.toJson(), isEmpty);
    });

    test('known pages are skipped, and one that fails keeps its events', () async {
      final asked = <String>[];
      final net = Net(MockClient((r) async {
        asked.add(r.url.path);
        return http.Response('', r.url.path == '/cai' ? 403 : 200);
      }))
        ..known = (_) => true;
      net.pages
        ..read('https://x.com/longe', [at('a', const Duration(days: 40))])
        ..read('https://x.com/cai', [at('b', const Duration(days: 2))]);
      final got = await readPages(net, ['https://x.com/longe', 'https://x.com/cai', 'https://x.com/nova'], (_, u) => [at(u, const Duration(days: 9))]).toList();
      expect(asked, ['/cai', '/nova']);
      expect(net.kept, {'a', 'b'});
      expect([for (final b in got) for (final e in b) e.id], ['https://x.com/nova']);
    });
  });

  test('pictures: a stable file name, old files and the excess trimmed', () async {
    expect(ImageFiles.fileName('https://a.com/1.jpg'), ImageFiles.fileName('https://a.com/1.jpg'));
    expect(ImageFiles.fileName('https://a.com/1.jpg'), isNot(ImageFiles.fileName('https://a.com/2.jpg')));
    final d = await Directory.systemTemp.createTemp('role_img');
    addTearDown(() => d.delete(recursive: true));
    final now = DateTime.now();
    for (final (name, days) in [('novo', 0), ('meio', 5), ('sobra', 10), ('velho', 40)]) {
      final f = File('${d.path}/$name');
      await f.writeAsBytes(List.filled(100, 1));
      await f.setLastModified(now.subtract(Duration(days: days)));
    }
    await ImageFiles.trim(d, limit: 250, now: now);
    expect({await for (final f in d.list()) f.uri.pathSegments.last}, {'novo', 'meio'});
  });

  test('what began before today is ongoing, not today', () {
    final now = DateTime.parse('2026-12-23T15:00:00Z');
    expect(dayGroup(DateTime.parse('2026-10-30T23:00:00Z'), now), ongoing);
    expect(dayGroup(DateTime.parse('2026-12-23T12:00:00Z'), now), 'Hoje');
    expect(dayGroup(DateTime.parse('2026-12-24T22:00:00Z'), now), 'Amanhã');
  });
}


/// Lists nothing until told to.
class _Slow extends _OneShot {
  _Slow(super.name, super.events);
  final go = Completer<void>();
  @override
  Stream<List<Event>> list(Net net) async* {
    await go.future;
    yield events;
  }
}

class _OneShot implements EventSource {
  _OneShot(this.name, this.events);
  @override
  final String name;
  final List<Event> events;
  @override
  Stream<List<Event>> list(Net net) async* {
    yield events;
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}

/// Lists one online event, which its details turn down.
class _Refuses implements EventSource {
  int asked = 0;
  @override
  String get name => 'x';
  @override
  Stream<List<Event>> list(Net net) async* {
    yield [Event(id: 'x-1', title: 'Curso online', category: 'outros', start: DateTime.utc(2099))];
  }

  @override
  Future<bool> details(Net net, Event e) async {
    asked++;
    return false;
  }
}
