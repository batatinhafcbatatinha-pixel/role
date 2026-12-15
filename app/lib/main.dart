import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'app_state.dart';
import 'data/store.dart';
import 'screens/clicked_screen.dart';
import 'screens/home_screen.dart';
import 'screens/map_screen.dart';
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
  state.refresh();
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // coming back to the app refreshes too, quietly, if the last time was a while ago
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) return;
    final st = AppScope.read(context);
    final last = st.updatedAt;
    if (last == null || DateTime.now().difference(last) > const Duration(minutes: 30)) st.refresh();
    st.locate();
  }

  @override
  Widget build(BuildContext context) {
    final pages = const [HomeScreen(), MapScreen(), ClickedScreen(), SettingsScreen()];
    return Scaffold(
      body: IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: _NavBar(index: _tab, onTap: (i) => setState(() => _tab = i)),
    );
  }
}

/// Bottom bar: hairline on top, ink for the current tab with a small orange mark, no pill.
class _NavBar extends StatelessWidget {
  const _NavBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  static const _items = [
    (Icons.local_activity_outlined, Icons.local_activity, 'Início'),
    (Icons.map_outlined, Icons.map, 'Mapa'),
    (Icons.bookmark_border, Icons.bookmark, 'Clicados'),
    (Icons.tune_outlined, Icons.tune, 'Ajustes'),
  ];

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(color: p.paper, border: Border(top: BorderSide(color: p.line))),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 62,
          child: Row(children: [
            for (var i = 0; i < _items.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == index,
                  button: true,
                  label: _items[i].$3,
                  child: InkResponse(
                    onTap: () => onTap(i),
                    radius: 36,
                    child: ExcludeSemantics(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(i == index ? _items[i].$2 : _items[i].$1, size: 24, color: i == index ? p.ink : p.muted),
                        const SizedBox(height: 3),
                        Text(
                          _items[i].$3,
                          style: TextStyle(fontSize: 11.5, fontWeight: i == index ? FontWeight.w600 : FontWeight.w400, color: i == index ? p.ink : p.muted),
                        ),
                        const SizedBox(height: 3),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          width: i == index ? 14 : 0,
                          height: 3,
                          decoration: BoxDecoration(color: p.accent, borderRadius: BorderRadius.circular(2)),
                        ),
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
