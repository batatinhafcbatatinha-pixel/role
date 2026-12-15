import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../screens/detail_screen.dart';
import '../theme.dart';

const _catLabel = {
  'show': 'SHOW',
  'comedia': 'STAND-UP',
  'teatro': 'TEATRO',
  'futebol': 'FUTEBOL',
  'circo': 'CIRCO',
  'infantil': 'INFANTIL',
  'festa': 'FESTA',
  'esporte': 'ESPORTE',
  'gastronomia': 'GASTRONOMIA',
};

/// Image of an event, decoded at the size shown (keeps memory low). Without one, a poster block
/// with the kind of event; a match shows both badges.
class EventImage extends StatelessWidget {
  const EventImage(this.event, {super.key, this.height = 170});
  final Event event;
  final double height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final placeholder = Container(
      height: height,
      width: double.infinity,
      color: p.line,
      padding: const EdgeInsets.all(16),
      alignment: Alignment.bottomLeft,
      child: Text(_catLabel[event.category] ?? 'EVENTO', style: poster(height * 0.28, p.card, spacing: 0.5)),
    );
    final url = event.image;
    if (url == null) return placeholder;
    if (event.category == 'futebol') {
      final badge = height * 0.56;
      Widget logo(String? u) => u == null
          ? Icon(Icons.shield_outlined, size: badge, color: p.muted)
          : Image.network(u, width: badge, height: badge, fit: BoxFit.contain, cacheWidth: (badge * 2.5).round(),
              errorBuilder: (_, _, _) => Icon(Icons.shield_outlined, size: badge, color: p.muted));
      return Container(
        height: height,
        width: double.infinity,
        color: p.line.withValues(alpha: 0.45),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          logo(url),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 0.14),
            child: Text('×', style: poster(height * 0.26, p.muted, weight: FontWeight.w700)),
          ),
          logo(event.image2),
        ]),
      );
    }
    final w = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round();
    return Image.network(
      url,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      cacheWidth: w,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (_, child, frame, sync) => sync || frame != null
          ? child
          : Container(height: height, color: p.line.withValues(alpha: 0.6)),
    );
  }
}

/// A paper ticket: image on top, a tear line with notches on both sides, then a stub with the
/// date and the event's details.
class EventCard extends StatelessWidget {
  const EventCard(this.event, {super.key, this.imageHeight = 170});
  final Event event;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final dist = st.distanceTo(event);
    final d = stub(event.start);
    final price = shortPrice(event);
    final shape = TicketBorder(notchAt: imageHeight);
    final tags = [
      if (event.meia != null) 'MEIA',
      if (event.idoso != null) 'IDOSO',
      if (event.solidario != null) 'SOLIDÁRIO',
      if (event.pcd != null) 'PCD',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Material(
        color: p.card,
        shape: shape.copyWith(side: BorderSide(color: p.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openEvent(context, event),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              EventImage(event, height: imageHeight),
              Positioned(
                left: 12,
                top: 12,
                child: Row(children: [
                  if (event.famous) _Flag('FAMOSO', p.accent, p.onAccent, icon: Icons.star_rounded),
                  if (event.soldOut) ...[const SizedBox(width: 6), _Flag('ESGOTADO', p.ink, p.paper)],
                ]),
              ),
            ]),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                // stub
                SizedBox(
                  width: 74,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(d.weekday, style: poster(13, p.muted, weight: FontWeight.w700, spacing: 1)),
                      const SizedBox(height: 4),
                      Text(d.day, style: poster(38, p.ink)),
                      const SizedBox(height: 4),
                      Text(d.month, style: poster(13, p.accent, weight: FontWeight.w700, spacing: 1)),
                    ]),
                  ),
                ),
                CustomPaint(size: const Size(1, double.infinity), painter: _Dashes(p.line)),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                        event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w600, height: 1.2, color: p.ink),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (event.timeKnown) hour(event.start),
                          event.venue.name ?? 'Porto Alegre',
                          if (dist != null) distance(dist),
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: p.muted),
                      ),
                      const SizedBox(height: 10),
                      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (price != null) ...[
                          if (price != 'GRÁTIS') Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('a partir de ', style: TextStyle(fontSize: 12, color: p.muted))),
                          Text(price, style: poster(21, p.ink, weight: FontWeight.w700)),
                        ] else
                          Text('preço no site', style: TextStyle(fontSize: 13, color: p.muted)),
                        const Spacer(),
                        for (final t in tags.take(3)) _Tag(t, p.tag),
                      ]),
                    ]),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Flag extends StatelessWidget {
  const _Flag(this.text, this.bg, this.fg, {this.icon});
  final String text;
  final Color bg;
  final Color fg;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(8, 5, 8, 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(4)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 3, bottom: 1), child: Icon(icon, size: 14, color: fg)),
          Text(text, style: poster(12.5, fg, weight: FontWeight.w700, spacing: 0.8)),
        ]),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, this.color);
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(left: 5),
        padding: const EdgeInsets.fromLTRB(5, 3, 5, 2),
        decoration: BoxDecoration(border: Border.all(color: color.withValues(alpha: 0.7)), borderRadius: BorderRadius.circular(3)),
        child: Text(text, style: poster(10.5, color, weight: FontWeight.w700, spacing: 0.6)),
      );
}

/// Vertical perforation between the stub and the rest.
class _Dashes extends CustomPainter {
  _Dashes(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2;
    for (double y = 8; y < size.height - 8; y += 7) {
      canvas.drawLine(Offset(0, y), Offset(0, y + 3.5), paint);
    }
  }

  @override
  bool shouldRepaint(_Dashes old) => old.color != color;
}

/// Rounded rectangle with a half-circle bitten out of each side at `notchAt`, like a ticket.
class TicketBorder extends OutlinedBorder {
  const TicketBorder({required this.notchAt, this.radius = 14, this.notch = 9, super.side});
  final double notchAt;
  final double radius;
  final double notch;

  Path _path(Rect r) {
    final outer = Path()..addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    final y = r.top + notchAt;
    final bites = Path()
      ..addOval(Rect.fromCircle(center: Offset(r.left, y), radius: notch))
      ..addOval(Rect.fromCircle(center: Offset(r.right, y), radius: notch));
    return Path.combine(PathOperation.difference, outer, bites);
  }

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect.deflate(side.width));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none) return;
    canvas.drawPath(_path(rect.deflate(side.width / 2)), side.toPaint());
  }

  @override
  TicketBorder copyWith({BorderSide? side}) => TicketBorder(notchAt: notchAt, radius: radius, notch: notch, side: side ?? this.side);

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(side.width);

  @override
  ShapeBorder scale(double t) => TicketBorder(notchAt: notchAt * t, radius: radius * t, notch: notch * t, side: side.scale(t));
}

void openEvent(BuildContext context, Event e) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(event: e)));
