[Português (Brasil)](README.md) | **English**

# Rolê

Every event in Porto Alegre (Brazil) in one app, with no account. Concerts, stand-up, theatre, circus, parties and
Grêmio and Inter matches, gathered from the ticket sites by the phone itself.

- **Home:** cards with image, date, venue and price, soonest first; sort by price or by distance (with location on).
- **Filters:** famous only, accessibility (PCD), seniors, half price, food-donation tickets, and by kind.
- **Famous only:** many Deezer fans, or a Wikipedia article about the person, band or club with lots of recent
  news, readers or followers. Grêmio and Inter matches always count.
- **Details:** description, price per sector (full and half), seniors, food donation, accessibility, opening act,
  map, and a buy button that opens the selling site (you pick one when several sell it).
- **No duplicates:** the same show on two sites is one card with both sites.
- **Map:** one pin per venue; tap to see its events. With location on, it opens at your place.
- **My clicks:** events you tapped Buy on, until the day of the event.
- **Settings:** light, dark or system theme; location on or off.

There is no server: on opening, the app shows what it kept and reads the ticket sites in the background. Everything
stays on the phone. Sites read today: Sympla (and Sympla Bileto), Uhuu, Clube do Ingresso, Ingresse, Ticketmaster, Fastix, Ticket360, Bilheteria Digital, Ticket for Fun, and football matches in Porto Alegre.

Build: `cd app && flutter test && flutter build apk --release --split-per-abi` (iOS: `flutter build ipa` on a Mac).

To check the real sites (events per site, requests, errors and rate limits): `LIVE=1 flutter test test/live_probe_test.dart`
in `app`. It takes about 20 minutes: a first full read makes some 1,300 requests, slowly on purpose.

MIT license.
