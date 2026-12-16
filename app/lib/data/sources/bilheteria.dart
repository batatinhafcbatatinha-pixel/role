// Bilheteria Digital: the state's list (/RS/as/1) has a card per event with its city; each event
// page writes everything in its text: "Data: 28/02/2027", "Horário do Show: 20:00", "Local: …",
// "Endereço: …", the sectors ("Plateia Gold - a partir de R$ 630,00") and the half-price rules.
import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import 'uhuu.dart' show uhuuDate;
import '../place.dart';

const _base = 'https://www.bilheteriadigital.com';

/// Event paths of the state's list that are in the city.
List<String> bilheteriaLinks(String html) {
  final out = <String>[];
  for (final m in RegExp(r'<li class="box-li-evento">\s*<a href="(/[^"]+)"(.*?)</li>\s*</ul>', dotAll: true).allMatches(html)) {
    final city = RegExp(r'class="cidade-box-evento">([^<]*)<').firstMatch(m[2]!)?[1] ?? '';
    if (fold(city).contains(fold(place.name)) && !out.contains(m[1])) out.add(m[1]!);
  }
  return out;
}

String? _field(String text, String label) =>
    RegExp('$label:\\s*([^\\n]+)', caseSensitive: false).firstMatch(text)?[1]?.trim();

Event? parseBilheteria(String html, String url) {
  final body = RegExp(r'class="conteudo-longo-texto">(.*?)</div>', dotAll: true).firstMatch(html)?[1];
  if (body == null) return null;
  final text = htmlToText(body);
  // "Data: 28/02/2027" or "Data: 13 de abril de 2027"
  final line = _field(text, 'Data') ?? '';
  final num = RegExp(r'(\d{2})/(\d{2})/(\d{4})').firstMatch(line);
  final day = num != null ? '${num[3]}-${num[2]}-${num[1]}' : uhuuDate(line, null)?.toIso8601String().substring(0, 10);
  if (day == null) return null;
  final time = RegExp(r'Hor[áa]rio(?: do show)?:\s*(\d{1,2})[:h](\d{2})?', caseSensitive: false).firstMatch(text) ??
      RegExp(r'In[íi]cio(?: do show)?:\s*(\d{1,2})[:h](\d{2})?', caseSensitive: false).firstMatch(text);
  final doors = RegExp(r'Abertura(?: da casa| dos port[õo]es)?:\s*(\d{1,2})[:h](\d{2})?', caseSensitive: false).firstMatch(text);
  final t = time ?? doors;
  final start = DateTime.parse('${day}T${(t?[1] ?? '21').padLeft(2, '0')}:${t?[2] ?? '00'}:00${place.tz}');

  final rawTitle = RegExp(r'<title>[^<|]*\|\s*Ingressos\s*([^<]+)</title>').firstMatch(html)?[1] ?? text.split('\n').first;
  final title = htmlToText(rawTitle).replaceAll(RegExp('\\s*[-–|]\\s*${RegExp.escape(place.name)}\\s*\$', caseSensitive: false), '').trim();

  // sectors: a later lot (general sale) replaces an earlier one (presale) of the same name
  final prices = <String, double>{};
  for (final m in RegExp(r'^[•\s]*(.+?)\s+[-–]\s+(?:a partir de\s+)?R\$\s*([\d.]+,\d{2})', multiLine: true).allMatches(text)) {
    final v = brl('R\$ ${m[2]}');
    if (v != null) prices[m[1]!.trim()] = v;
  }
  final rulesAt = text.indexOf(RegExp('MEIA-ENTRADA', caseSensitive: false));
  return Event(
    id: 'bilheteria-${Uri.parse(url).pathSegments.last}',
    title: title,
    category: category(null, '$title $text'),
    start: start,
    timeKnown: t != null,
    image: RegExp(r'property="og:image" content="([^"]+)"').firstMatch(html)?[1],
    description: rulesAt > 0 ? text.substring(0, rulesAt).trim() : text,
    rules: rulesAt > 0 ? text.substring(rulesAt).trim() : null,
    venue: Venue(name: _field(text, 'Local'), address: _field(text, 'Endereço'), city: place.name),
    tickets: [for (final p in prices.entries) Ticket(p.key, p.value)],
    sources: [Source('Bilheteria Digital', url)],
    detailed: true,
  );
}

class Bilheteria implements EventSource {
  @override
  String get name => 'Bilheteria Digital';

  @override
  Stream<List<Event>> list(Net net) async* {
    final links = bilheteriaLinks(await net.text('$_base/${place.uf}/as/1') ?? '');
    final batch = <Event>[];
    for (final p in links) {
      final html = await net.text('$_base$p').catchError((_) => null);
      final e = html == null ? null : parseBilheteria(html, '$_base$p');
      if (e != null && !unwanted(null, e.title)) batch.add(e);
      if (batch.length == 4) {
        yield [...batch];
        batch.clear();
      }
    }
    if (batch.isNotEmpty) yield batch;
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
