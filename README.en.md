[Português (Brasil)](README.md) | **English**

# Rolê

Every event in your city in one app, with no account. Concerts, stand-up, theatre, circus, parties, football and
cinema sessions, gathered from the ticket sites by the phone itself. Works in any city in Brazil.

<table align="center">
  <tr>
    <td align="center" valign="top"><img src="docs/screenshots/inicio.png" width="230"><br><sub><b>Home</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/cinema.png" width="230"><br><sub><b>Cinema</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/filme.png" width="230"><br><sub><b>A film's sessions</b></sub></td>
  </tr>
  <tr>
    <td align="center" valign="top"><img src="docs/screenshots/mapa.png" width="230"><br><sub><b>Map</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/salvos.png" width="230"><br><sub><b>Saved</b></sub></td>
    <td align="center" valign="top"><img src="docs/screenshots/cidade.png" width="230"><br><sub><b>Any city</b></sub></td>
  </tr>
</table>

- **Home:** cards with image, date, venue and price, soonest first; sort by price or by distance (with location on).
- **Filters:** famous only, accessibility (PCD), seniors, half price, food-donation tickets, and by kind.
- **City:** any of Brazil's 5,570 municipalities; tap the city's name at the top (or in Settings) to search for
  another or take the nearest one.
- **Famous only:** each act is measured against its own genre (metal with metal, comedy with comedy), by Deezer fans
  and Wikipedia readers, and one from the chosen city's state needs far less. Big clubs' and national leagues'
  matches always count.
- **Details:** description, price per sector (full and half), seniors, food donation, accessibility, opening act,
  map, and a buy button that opens the selling site (you pick one when several sell it).
- **No duplicates:** the same show on two sites is one card with both sites.
- **Cinema:** the films showing in the city (Ingresso.com), and each one's sessions by day and cinema, dubbed or
  subtitled, 3D, price; a time opens the checkout. Sessions already begun are not shown.
- **Map:** one pin per venue (venues close together become one mark with their count; tap to zoom); tap a pin to
  see its events. It opens on the city, or at your place with location on.
  OpenStreetMap tiles, no key.
- **Saved:** tap the bookmark on any card to keep the event, until its day.
- **Settings:** light, dark or system theme; location on or off; on Android, the app updates itself from here.

There is no server: on opening, the app shows what it kept and, once a day, reads the ticket sites again in the background (pull the list down to do it now). Everything
stays on the phone. Sites read today: Sympla (and Sympla Bileto), Uhuu, Clube do Ingresso, Ingresse, Ticketmaster,
Fastix, Ticket360, Bilheteria Digital, Ticket for Fun, football matches in the city (ESPN) and Ingresso.com's
cinemas, each asked for the chosen city. The municipality list comes from
[kelvins/municipios-brasileiros](https://github.com/kelvins/municipios-brasileiros) (MIT).

Build: `cd app && flutter test && flutter build apk --release --split-per-abi` (iOS: `BYPASS_PERMISSION_LOCATION_ALWAYS=1 flutter build ipa` on a Mac; location is only used while the app is open).

To check the real sites (events per site, requests, errors and rate limits): `LIVE=1 flutter test test/live_probe_test.dart`
in `app` (`CITY="Curitiba/PR"` for another city). It takes about 20 minutes: a first full read makes some 1,300 requests, slowly on purpose.

MIT license.
