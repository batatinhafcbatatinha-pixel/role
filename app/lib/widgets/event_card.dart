import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../format.dart';
import '../screens/detail_screen.dart';

/// Image of an event, sized for what is shown (keeps memory low), with a plain placeholder.
class EventImage extends StatelessWidget {
  const EventImage(this.event, {super.key, this.height = 150});
  final Event event;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      height: height,
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(_icon(event.category), size: 40, color: scheme.onSurfaceVariant),
    );
    final url = event.image;
    if (url == null) return placeholder;
    final w = (MediaQuery.sizeOf(context).width * MediaQuery.devicePixelRatioOf(context)).round();
    // a match: both badges, so the game is recognized at a glance
    if (event.category == 'futebol') {
      final badge = height * 0.62;
      Widget logo(String? u) => u == null
          ? Icon(Icons.shield_outlined, size: badge, color: scheme.onSurfaceVariant)
          : Image.network(u, width: badge, height: badge, fit: BoxFit.contain, cacheWidth: (badge * 2).round(),
              errorBuilder: (_, _, _) => Icon(Icons.shield_outlined, size: badge, color: scheme.onSurfaceVariant));
      return Container(
        height: height,
        width: double.infinity,
        color: scheme.surfaceContainerHighest,
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          logo(url),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: height * 0.12),
            child: Text('x', style: TextStyle(fontSize: height * 0.2, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant)),
          ),
          logo(event.image2),
        ]),
      );
    }
    return Image.network(
      url,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      cacheWidth: w,
      errorBuilder: (_, _, _) => placeholder,
      frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : placeholder,
    );
  }
}

IconData _icon(String category) => switch (category) {
      'show' => Icons.music_note,
      'comedia' => Icons.theater_comedy,
      'teatro' => Icons.theaters,
      'futebol' => Icons.sports_soccer,
      'circo' => Icons.celebration,
      'infantil' => Icons.child_care,
      'festa' => Icons.nightlife,
      'esporte' => Icons.directions_run,
      'gastronomia' => Icons.restaurant,
      _ => Icons.event,
    };

class EventCard extends StatelessWidget {
  const EventCard(this.event, {super.key});
  final Event event;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dist = st.distanceTo(event);
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: InkWell(
        onTap: () => openEvent(context, event),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(children: [
              EventImage(event),
              if (event.famous)
                Positioned(
                  left: 10,
                  top: 10,
                  child: _Badge(icon: Icons.star, text: 'Famoso', color: scheme.primary, onColor: scheme.onPrimary),
                ),
              if (event.soldOut)
                Positioned(right: 10, top: 10, child: _Badge(text: 'Esgotado', color: scheme.error, onColor: scheme.onError)),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(when(event.start, time: event.timeKnown).toUpperCase(),
                      style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700, letterSpacing: 0.4)),
                  const SizedBox(height: 4),
                  Text(event.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(Icons.place_outlined, size: 16, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        event.venue.name ?? event.venue.city ?? 'Porto Alegre',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    if (dist != null) Text(distance(dist), style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Text(priceLine(event), style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    if (event.meia != null) _Tag('Meia'),
                    if (event.idoso != null) _Tag('Idoso'),
                    if (event.solidario != null) _Tag('Solidário'),
                    if (event.pcd != null) _Tag('PCD'),
                  ]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({this.icon, required this.text, required this.color, required this.onColor});
  final IconData? icon;
  final String text;
  final Color color;
  final Color onColor;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 14, color: onColor), const SizedBox(width: 3)],
          Text(text, style: TextStyle(color: onColor, fontSize: 12, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _Tag extends StatelessWidget {
  const _Tag(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(fontSize: 11, color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600)),
    );
  }
}

void openEvent(BuildContext context, Event e) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(event: e)));
