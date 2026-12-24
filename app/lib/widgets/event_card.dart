import 'dart:io';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/event.dart';
import '../data/images.dart';
import '../data/place.dart';
import '../format.dart';
import '../screens/detail_screen.dart';
import '../theme.dart';

/// Sites draw their pictures at about 1.91:1 (1400×733); shown like that, nothing is cut.
const eventAspect = 1.91;

/// Image of an event, decoded at the size shown (keeps memory low). A match shows both badges;
/// without a picture, a plain well with an icon of the kind.
class EventImage extends StatelessWidget {
  const EventImage(this.event, {super.key, this.height});
  final Event event;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return LayoutBuilder(builder: (context, c) {
      final h = height ?? c.maxWidth / eventAspect;
      final placeholder = Container(
        height: h,
        width: double.infinity,
        color: p.field,
        alignment: Alignment.center,
        child: Icon(_icon(event.category), size: h * 0.22, color: p.muted),
      );
      final url = event.image;
      if (url == null) return placeholder;
      if (event.category == 'futebol') {
        final badge = h * 0.5;
        Widget logo(String? u) => u == null
            ? Icon(Icons.shield_outlined, size: badge, color: p.muted)
            : _image(u, width: badge, height: badge, fit: BoxFit.contain, cache: (badge * 2.5).round(), error: Icon(Icons.shield_outlined, size: badge, color: p.muted));
        return Container(
          height: h,
          width: double.infinity,
          color: p.field,
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            logo(url),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: h * 0.12),
              child: Text('×', style: TextStyle(fontSize: h * 0.18, color: p.muted)),
            ),
            logo(event.image2),
          ]),
        );
      }
      final w = (c.maxWidth.isFinite ? c.maxWidth : MediaQuery.sizeOf(context).width) * MediaQuery.devicePixelRatioOf(context);
      return _image(url, width: double.infinity, height: h, fit: BoxFit.cover, cache: w.round(), error: placeholder, loading: Container(height: h, color: p.field));
    });
  }
}

Widget _image(String url, {required double width, required double height, required BoxFit fit, required int cache, required Widget error, Widget? loading}) {
  // file: pictures only come from the screenshot tests
  final provider = url.startsWith('file:') ? FileImage(File.fromUri(Uri.parse(url))) as ImageProvider : KeptImage(url);
  return Image(
    image: ResizeImage.resizeIfNeeded(cache, null, provider),
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (_, _, _) => error,
    frameBuilder: loading == null ? null : (_, child, frame, sync) => sync || frame != null ? child : loading,
  );
}

IconData _icon(String category) => switch (category) {
      'show' => Icons.music_note_outlined,
      'comedia' => Icons.mic_none,
      'teatro' => Icons.theater_comedy_outlined,
      'futebol' => Icons.sports_soccer,
      'circo' => Icons.celebration_outlined,
      'infantil' => Icons.child_care,
      'festa' => Icons.nightlife,
      'esporte' => Icons.directions_run,
      'gastronomia' => Icons.restaurant,
      _ => Icons.event_outlined,
    };

/// An event in a list: the picture, then when, what, where and how much.
class EventCard extends StatelessWidget {
  const EventCard(this.event, {super.key});
  final Event event;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final dist = st.distanceTo(event);
    final price = shortPrice(event);
    final extras = [
      if (event.meia != null) 'meia',
      if (event.idoso != null) 'idoso',
      if (event.pcd != null) 'PCD',
      if (event.solidario != null) 'solidário',
    ];
    return Semantics(
      button: true,
      child: InkWell(
        onTap: () => openEvent(context, event),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 26),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Stack(children: [
                EventImage(event),
                if (event.famous || event.soldOut)
                  Positioned(
                    left: 8,
                    top: 8,
                    child: _Label(event.soldOut ? 'Esgotado' : 'Famoso'),
                  ),
                Positioned(right: 6, top: 6, child: SaveButton(event)),
              ]),
            ),
            const SizedBox(height: 10),
            Text(
              eventWhen(event),
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: p.muted),
            ),
            const SizedBox(height: 3),
            Text(event.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: bold(17, p.ink)),
            const SizedBox(height: 3),
            Text(
              [event.venue.name ?? event.venue.city ?? place.name, if (dist != null) distance(dist)].join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14, color: p.muted),
            ),
            const SizedBox(height: 5),
            Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: price == null ? 'Preço no site' : (price == 'GRÁTIS' ? 'Grátis' : 'A partir de $price'),
                  style: TextStyle(fontWeight: FontWeight.w600, color: p.ink),
                ),
                if (extras.isNotEmpty) TextSpan(text: '  ·  ${extras.join(', ')}', style: TextStyle(color: p.muted)),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The bookmark on a card's picture: saves the event (or forgets it), without opening it.
class SaveButton extends StatelessWidget {
  const SaveButton(this.event, {super.key});
  final Event event;

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final saved = st.isSaved(event);
    return Semantics(
      button: true,
      label: saved ? 'Tirar dos salvos' : 'Salvar',
      child: Material(
        color: const Color(0x99000000),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => st.toggleSaved(event),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Icon(saved ? Icons.bookmark : Icons.bookmark_border, size: 22, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xE6000000), borderRadius: BorderRadius.circular(4)),
        child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.white)),
      );
}

void openEvent(BuildContext context, Event e) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => DetailScreen(event: e)));
