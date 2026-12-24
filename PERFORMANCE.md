# Performance

## 2026-12-24: fewer requests, measured on a Galaxy S10e

Porto Alegre, Android 12, profile builds, over Wi-Fi. Requests come from the app's own log (`adb logcat -s flutter`,
lines `ROLE_NET`); the bytes of a reopening come from the phone's `wlan0` counter.

| Metric | Before | After |
|---|---|---|
| Reading every site's listing again | 115 requests, about 10 MB | 38 requests, about 3 MB |
| Details of events turned down before (online, cancelled) | about 20 requests, every refresh | 0 |
| Reopening the app and scrolling five screens | 6.4 MB, every time | 14 KB |
| Frames over 20 ms while scrolling the home | 1.7–2.1% (while refreshing) | 0.5% (idle) |
| Cold start, same data (median) | 603 ms | 619 ms |

The two frame figures were taken in different conditions and are not a comparison: scrolling was already
smooth. The "after" refresh ran minutes after the one before it; a day later it also reads the pages of
events less than a week away and the new ones, so it costs more than this. A first refresh still reads everything.

- `pages.dart` remembers which event pages were read. One with nothing for the city is read again after 7 days;
  one with an event of the city after 3 days, or every time when the event is less than 7 days away. A page that
  fails to answer now keeps its events (they used to leave the list).
- `images.dart` keeps pictures and posters in the app's cache folder (120 MB, 30 days). Flutter's own image
  cache is only in memory. Downloads now count in Ajustes › Requisições.
- Football asks ESPN for a month at a time instead of a day (13 requests → 8).
- The cinema tab keeps the city's id, and each film's days for 12 hours.
- The English Wikipedia is asked only about names with 1,000 fans or more on Deezer (it was asked 282 times
  in the first session measured). The effect on a first refresh was not measured.

## 2026-12-16: merging, folding and saving off the hot path

### What costs what

Measured with `app/tool/bench_data.dart`, an AOT-compiled benchmark of the pure-Dart data layer over
synthetic but realistic events (titles, tickets, Portuguese descriptions with accents, 5 sites, about
10% listed twice). 800 events is about Porto Alegre's size (Sympla alone lists ~330); 2000 stands for a
bigger city. The store file is 2.1 MB for 800 events and 5.2 MB for 2000.

On every refresh tick (every 600 ms while the sites are read) the app runs `Collector.visible()`,
which merges duplicates (`dedupe`). Every event's description is folded (`fold`) when it is enriched,
and every search folds each event's title and venue. The store is saved to a JSON file three times per
refresh and on every bookmark or theme change. Those were the costs worth cutting:

| Metric (AOT on a Windows desktop, median) | Before | After |
|---|---|---|
| `dedupe`, 800 events | 39 ms | 6.6 ms |
| `dedupe`, 2000 events | 207–350 ms | 25 ms |
| `fold` of every description, 800 events | 71 ms | 13 ms |
| `fold` of every description, 2000 events | 177–257 ms | 32 ms |
| Search filter, 2-word query, 800 events | 4.3 ms | 1.9 ms |
| Longest main-isolate stall during a save, 800 events | 41–55 ms | 16–20 ms |
| Longest main-isolate stall during a save, 2000 events | 105–133 ms | 21–29 ms |
| `flutter test` | 43 passed | 45 passed (2 new) |
| Release APK arm64-v8a / armeabi-v7a / x86_64 | 19,452,493 / 17,351,063 / 20,753,784 B | unchanged (no size work) |

Ranges are the medians of separate runs: other builds were running on the machine, so before and
after were run interleaved, several times each. A phone is slower than this desktop; the ratios are
what carries over.

### Changes

- `fold()` (parse.dart) walked the runes, building a one-character string and looking it up in a map
  for each. It now lower-cases once, scans code units against a 29-entry table, and returns the text
  as is when it has no accent to fold.
- `dedupe()` (merge.dart) worked out both events' day, folded performer and title words (with a
  `RegExp` built per word) for every pair it compared. Each event's key is now worked out once, and
  again only for a twin whose start moves.
- `Store.save()` (store.dart) now hands a copy of the data to `Isolate.run`, which encodes and writes
  the file. The UI isolate only pays for the copy. The total time of a save is about the same.

The merge and fold give the same results as before: the benchmark prints a signature of the merged
events and of `fold` over every test page and description; it is identical before and after (800 and
2000 events). A new test checks `fold`, another writes the store file and reads it back.

### How to measure

```sh
cd app
dart compile exe tool/bench_data.dart -o build/bench_data.exe
build/bench_data.exe 800     # and 2000
flutter test
flutter build apk --release --split-per-abi
```

For a before/after comparison, copy `lib/data/{event,parse,merge,place}.dart` from the older commit
next to a copy of the benchmark, point its imports there, and run both executables in turns.

### Not changed, and why

- Loading the store stays on the main isolate. It runs before the first frame, when nothing else
  needs that isolate; in `Isolate.run` it took longer in total (48 ms against 38 ms for 800 events).
- The site parsers (regular expressions over 10–125 KB pages) run once per page and wait on the
  network, paced at one call per 350 ms to 1.2 s per host; moving them to an isolate would copy each
  page for little gain.
- Lists are already lazy (`SliverList.builder`, `GridView.builder`; the city list is capped at 60),
  pictures are decoded at the size shown (`ResizeImage`), and tabs are built only when first opened.
- APK: already split per ABI, with R8 and icon tree-shaking. The unused `material_ui` dependency only
  adds a second copy of a 5 KB (compressed) shader; left alone. `libflutter.so` (11 MB) and the Dart
  code (7 MB) are most of the arm64 APK.
- Not measured here: time on a real phone (the phone and the emulator were in use) and the live sites
  (a full refresh is ~1300 real requests, and Sympla answers fast clients with a Cloudflare challenge).
