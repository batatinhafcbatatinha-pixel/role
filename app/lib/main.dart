import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_state.dart';
import 'data/store.dart';
import 'screens/cinema_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
import 'screens/saved_screen.dart';
import 'screens/settings_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('pt_BR');
  final store = await Store.open();
  final state = AppState(store);
  runApp(RoleApp(state: state));
  // what the phone had shows at once; the sites are read in the background
  state.locate();
  state.refreshIfOld();
}

class RoleApp extends StatelessWidget {
  const RoleApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: ListenableBuilder(
        listenable: state,
        builder: (context, _) => MaterialApp(
          title: 'Rolê',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Brightness.light),
          darkTheme: buildTheme(Brightness.dark),
          themeMode: state.themeMode,
          locale: const Locale('pt', 'BR'),
          supportedLocales: const [Locale('pt', 'BR')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // the status bar's clock follows the app's theme, not the phone's: an iPhone in light mode
          // with the app in dark would draw it black on black where there is no top bar (Início)
          builder: (context, child) {
            final b = Theme.of(context).brightness;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarBrightness: b, // iOS: the brightness behind it
                statusBarIconBrightness: b == Brightness.dark ? Brightness.light : Brightness.dark, // Android: its icons
              ),
              child: child!,
            );
          },
          home: const Shell(),
        ),
      ),
    );
  }
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int _tab = 0;
  final _opened = {0};

  /// One per tab, given as its primary: touching the open tab, or the top of an iPhone's screen, goes
  /// to the top of that list alone, and a short list can still be pulled to refresh.
  final _scrolls = [for (var i = 0; i < 5; i++) ScrollController()];

  void _open(int i) {
    final scroll = _scrolls[i];
    if (i == _tab && scroll.hasClients) {
      scroll.animateTo(0, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
      return;
    }
    setState(() => _opened.add(_tab = i));
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _scrolls) {
      s.dispose();
    }
    super.dispose();
  }

  // coming back to the app refreshes too, quietly, if the last time was over a day ago
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    final st = AppScope.read(context);
    st.refreshIfOld();
    st.locate();
  }

  @override
  Widget build(BuildContext context) {
    const pages = [HomeScreen(), CinemaScreen(), MapScreen(), SavedScreen(), SettingsScreen()];
    // a tab is built the first time it is opened (Cinema asks Ingresso.com only then), and kept after
    // "voltar" on another tab goes to Início; there, it leaves the app
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (left, _) {
        if (!left) setState(() => _tab = 0);
      },
      child: Scaffold(
      body: IndexedStack(index: _tab, children: [
        for (var i = 0; i < pages.length; i++) _opened.contains(i) ? PrimaryScrollController(controller: _scrolls[i], child: pages[i]) : const SizedBox.shrink(),
      ]),
      bottomNavigationBar: _NavBar(index: _tab, onTap: _open),
    ));
  }
}

/// Bottom bar: icons and names, the current one in full ink.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.home_outlined, Icons.home, 'Início'),
    (Icons.movie_outlined, Icons.movie, 'Cinema'),
    (Icons.map_outlined, Icons.map, 'Mapa'),
    (Icons.bookmark_border, Icons.bookmark, 'Salvos'),
    (Icons.settings_outlined, Icons.settings, 'Ajustes'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.line, width: 0.6))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 58,
          child: Row(children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == index,
                  button: true,
                  label: _items[i].$3,
                  child: InkResponse(
                    onTap: () => onTap(i),
                    radius: 32,
                    child: ExcludeSemantics(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(i == index ? _items[i].$2 : _items[i].$1, size: 25, color: i == index ? p.ink : p.muted),
                        const SizedBox(height: 2),
                        Text(_items[i].$3, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: i == index ? p.ink : p.muted)),
                      ]),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
