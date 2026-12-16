// One event as the app shows it: what the card needs, then the details (sectors, discounts,
// accessibility, opening act, the sites that sell it).

class Venue {
  String? name;
  String? address;
  String? city;
  double? lat;
  double? lng;

  Venue({this.name, this.address, this.city, this.lat, this.lng});

  bool get located => lat != null && lng != null;

  factory Venue.fromJson(Map<String, dynamic> j) => Venue(
        name: j['name'],
        address: j['address'],
        city: j['city'],
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );

  Map<String, dynamic> toJson() => {'name': name, 'address': address, 'city': city, 'lat': lat, 'lng': lng};
}

class Ticket {
  final String name;
  final double? price;
  const Ticket(this.name, this.price);

  factory Ticket.fromJson(Map<String, dynamic> j) => Ticket(j['name'] ?? '', (j['price'] as num?)?.toDouble());
  Map<String, dynamic> toJson() => {'name': name, 'price': price};
}

/// One row of the price table: a sector with its full and half price, and any other ticket kind.
class Sector {
  final String name;
  double? inteira;
  double? meia;
  final List<(String kind, String label, double price)> outros;

  Sector(this.name, {this.inteira, this.meia, List<(String, String, double)>? outros}) : outros = outros ?? [];

  factory Sector.fromJson(Map<String, dynamic> j) => Sector(
        j['name'],
        inteira: (j['inteira'] as num?)?.toDouble(),
        meia: (j['meia'] as num?)?.toDouble(),
        outros: [for (final o in (j['outros'] as List? ?? [])) (o['kind'] as String, o['label'] as String, (o['price'] as num).toDouble())],
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'inteira': inteira,
        'meia': meia,
        'outros': [for (final o in outros) {'kind': o.$1, 'label': o.$2, 'price': o.$3}],
      };
}

/// A discount or access option: present, with its price when known.
class Offer {
  final double? price;
  final String? note;
  const Offer({this.price, this.note});

  static Offer? fromJson(Object? j) => j is Map ? Offer(price: (j['price'] as num?)?.toDouble(), note: j['note']) : null;
  Map<String, dynamic> toJson() => {'price': price, 'note': note};
}

class Source {
  final String site;
  final String url;
  const Source(this.site, this.url);

  factory Source.fromJson(Map<String, dynamic> j) => Source(j['site'], j['url']);
  Map<String, dynamic> toJson() => {'site': site, 'url': url};
}

class Event {
  final String id;
  String title;
  String category;
  DateTime start;
  DateTime? end;
  String? image;
  /// Second picture: the visiting club's badge in a match.
  String? image2;
  String description;
  String? rules;
  Venue venue;
  List<Ticket> tickets;
  double? priceFrom;
  bool isFree;
  bool soldOut;
  /// False when the site gives only the day (the hour then is a placeholder and is not shown).
  bool timeKnown;
  List<Source> sources;
  String? league;

  // filled by enrichment
  List<String> performers;
  bool famous;
  String? famousName;
  List<Sector> sectors;
  Offer? meia;
  Offer? idoso;
  Offer? solidario;
  Offer? pcd;
  String? opening;

  /// Details (tickets, venue, description) were fetched from the event's own page.
  bool detailed;
  /// Fame was checked for the current performers.
  bool fameChecked;
  /// Where the details come from (the site's own id), to fetch them later.
  final String? detailKey;

  Event({
    required this.id,
    required this.title,
    required this.category,
    required this.start,
    this.end,
    this.image,
    this.image2,
    this.description = '',
    this.rules,
    Venue? venue,
    List<Ticket>? tickets,
    this.priceFrom,
    this.isFree = false,
    this.soldOut = false,
    this.timeKnown = true,
    List<Source>? sources,
    this.league,
    List<String>? performers,
    this.famous = false,
    this.famousName,
    List<Sector>? sectors,
    this.meia,
    this.idoso,
    this.solidario,
    this.pcd,
    this.opening,
    this.detailed = false,
    this.fameChecked = false,
    this.detailKey,
  })  : venue = venue ?? Venue(),
        tickets = tickets ?? [],
        sources = sources ?? [],
        performers = performers ?? [],
        sectors = sectors ?? [];

  /// When it is over: its end, or 5 hours after it starts. An end years after the start is a site's
  /// "never ends" placeholder (Sympla writes the year 4209), not a date, and so is a show, party or
  /// comedy night that "lasts" more than 3 days (organizers put the end of sales there: a party on
  /// 30/10 "until 31/12"): the start counts then. Exhibitions and seasons keep their long ends.
  DateTime get endsAt {
    final e = end;
    final days = e?.difference(start).inDays ?? 0;
    final bogus = days >= 730 || (days > 3 && const {'show', 'festa', 'comedia'}.contains(category));
    return e != null && !bogus ? e : start.add(const Duration(hours: 5));
  }
  bool get isOver => endsAt.isBefore(DateTime.now());

  factory Event.fromJson(Map<String, dynamic> j) => Event(
        id: j['id'],
        title: j['title'],
        category: j['category'] ?? 'outros',
        start: DateTime.parse(j['start']),
        end: j['end'] != null ? DateTime.parse(j['end']) : null,
        image: j['image'],
        image2: j['image2'],
        description: j['description'] ?? '',
        rules: j['rules'],
        venue: Venue.fromJson(Map<String, dynamic>.from(j['venue'] ?? {})),
        tickets: [for (final t in (j['tickets'] as List? ?? [])) Ticket.fromJson(Map<String, dynamic>.from(t))],
        priceFrom: (j['priceFrom'] as num?)?.toDouble(),
        isFree: j['isFree'] ?? false,
        soldOut: j['soldOut'] ?? false,
        timeKnown: j['timeKnown'] ?? true,
        sources: [for (final s in (j['sources'] as List? ?? [])) Source.fromJson(Map<String, dynamic>.from(s))],
        league: j['league'],
        performers: [for (final p in (j['performers'] as List? ?? [])) p as String],
        famous: j['famous'] ?? false,
        famousName: j['famousName'],
        sectors: [for (final s in (j['sectors'] as List? ?? [])) Sector.fromJson(Map<String, dynamic>.from(s))],
        meia: Offer.fromJson(j['meia']),
        idoso: Offer.fromJson(j['idoso']),
        solidario: Offer.fromJson(j['solidario']),
        pcd: Offer.fromJson(j['pcd']),
        opening: j['opening'],
        detailed: j['detailed'] ?? false,
        fameChecked: j['fameChecked'] ?? false,
        detailKey: j['detailKey'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'category': category,
        'start': start.toUtc().toIso8601String(),
        'end': end?.toUtc().toIso8601String(),
        'image': image,
        'image2': image2,
        'description': description,
        'rules': rules,
        'venue': venue.toJson(),
        'tickets': [for (final t in tickets) t.toJson()],
        'priceFrom': priceFrom,
        'isFree': isFree,
        'soldOut': soldOut,
        'timeKnown': timeKnown,
        'sources': [for (final s in sources) s.toJson()],
        'league': league,
        'performers': performers,
        'famous': famous,
        'famousName': famousName,
        'sectors': [for (final s in sectors) s.toJson()],
        'meia': meia?.toJson(),
        'idoso': idoso?.toJson(),
        'solidario': solidario?.toJson(),
        'pcd': pcd?.toJson(),
        'opening': opening,
        'detailed': detailed,
        'fameChecked': fameChecked,
        'detailKey': detailKey,
      };
}

/// The categories the app filters by, in the order of the chips.
const categories = <String, String>{
  'show': 'Shows',
  'comedia': 'Comédia',
  'teatro': 'Teatro',
  'futebol': 'Futebol',
  'circo': 'Circo',
  'infantil': 'Infantil',
  'festa': 'Festas',
  'esporte': 'Esportes',
  'gastronomia': 'Gastronomia',
  'outros': 'Outros',
};
