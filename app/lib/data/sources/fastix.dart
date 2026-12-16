// Fastix: its site reads the events straight from its Supabase, with the public (anon) key every
// visitor's browser gets. Listing, description, venue with coordinates and cover are open; prices
// are not, so the cards say "Preço no site". The state is written either way ("RS" or "Rio Grande do Sul").
import '../event.dart';
import '../net.dart';
import '../parse.dart';
import 'source.dart';
import '../place.dart';

const _api = 'https://api.fastix.com.br';
const _anon = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InRhcmZ3enJlaGVtdnZqcG5pa2R2Iiwicm9sZSI6ImFub24iLCJpYXQiOjE2OTc1NjAwMjEsImV4cCI6MjAxMzEzNjAyMX0.zjwA66ySdN-3tDr3ae6oIe4yqVEITra6gi-nbM5waBo';

/// One row (event + venue) → event, if it is in the city and not cancelled.
Event? fastixEvent(Map r) {
  final v = r['venue'] as Map? ?? {};
  if (!place.isNamed('${v['city'] ?? ''}') || r['canceled_at'] != null) return null;
  final start = DateTime.tryParse('${r['start_date']}${place.tz}');
  if (start == null) return null;
  final title = '${r['name'] ?? ''}'.replaceAll(RegExp('\\s+em ${RegExp.escape(place.name)}\\s*\$', caseSensitive: false), '').trim();
  final desc = htmlToText('${r['description'] ?? ''}');
  final cover = r['cover_mobile'] ?? r['cover_desktop'];
  return Event(
    id: 'fastix-${r['id']}',
    title: title,
    category: category(null, '$title $desc'),
    start: start,
    end: r['end_date'] == null ? null : DateTime.tryParse('${r['end_date']}${place.tz}'),
    image: cover == null ? null : '$_api/storage/v1/object/public/images/$cover',
    description: desc,
    venue: Venue(
      name: v['name'],
      address: v['formatted_address'],
      city: place.name,
      lat: double.tryParse('${v['latitude']}'),
      lng: double.tryParse('${v['longitude']}'),
    ),
    sources: [Source('Fastix', 'https://fastix.com.br/events/${r['slug']}')],
    detailed: true,
  );
}

class Fastix implements EventSource {
  @override
  String get name => 'Fastix';

  @override
  Stream<List<Event>> list(Net net) async* {
    final today = DateTime.now().toUtc().subtract(const Duration(hours: 9)).toIso8601String().substring(0, 10);
    final rows = await net.json(
      '$_api/rest/v1/events?select=id,name,slug,start_date,end_date,description,cover_mobile,cover_desktop,canceled_at,'
      'venue:venues!inner(city,state,name,formatted_address,latitude,longitude)'
      '&venues.state=in.(${place.uf},%22${Uri.encodeComponent(place.state)}%22)&status=eq.public&start_date=gte.$today&order=start_date',
      headers: {'apikey': _anon, 'Authorization': 'Bearer $_anon'},
    );
    yield [
      for (final r in rows as List? ?? [])
        if (fastixEvent(r as Map) case final e? when !unwanted(null, e.title)) e,
    ];
  }

  @override
  Future<bool> details(Net net, Event e) async => true;
}
