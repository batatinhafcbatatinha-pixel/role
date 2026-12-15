import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/collector.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final updated = st.updatedAt;
    return Scaffold(
      appBar: AppBar(title: const Text('AJUSTES'), centerTitle: false),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const _Header('Aparência'),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
          child: Row(children: [
            for (final (mode, label, icon) in const [
              (ThemeMode.system, 'Do celular', Icons.brightness_auto_outlined),
              (ThemeMode.light, 'Claro', Icons.light_mode_outlined),
              (ThemeMode.dark, 'Escuro', Icons.dark_mode_outlined),
            ])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: mode == ThemeMode.dark ? 0 : 8),
                  child: _ThemeOption(label: label, icon: icon, on: st.themeMode == mode, onTap: () => st.themeMode = mode),
                ),
              ),
          ]),
        ),
        const _Header('Localização'),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: const Text('Usar minha localização', style: TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('O mapa abre na sua casa e dá para ordenar pelo que está mais perto. Fica só no seu celular.', style: TextStyle(color: p.muted, height: 1.35)),
          ),
          value: st.useLocation,
          onChanged: st.setUseLocation,
        ),
        if (st.locationError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 12, 0),
            child: Row(children: [
              Icon(Icons.info_outline, size: 18, color: p.accent),
              const SizedBox(width: 8),
              Expanded(child: Text(st.locationError!, style: TextStyle(color: p.ink))),
              TextButton(onPressed: Geolocator.openAppSettings, child: const Text('Abrir ajustes')),
            ]),
          ),
        const _Header('Eventos'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text(st.refreshing ? 'Atualizando…' : 'Atualizar agora', style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            updated == null ? 'Ainda não atualizado' : 'Última vez ${_ago(updated)}. Também atualiza sozinho quando você abre o app.',
            style: TextStyle(color: p.muted),
          ),
          trailing: st.refreshing
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
              : Icon(Icons.refresh, color: p.ink),
          enabled: !st.refreshing,
          onTap: st.refresh,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in allSources)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: st.failures.containsKey(s.name) ? p.accent : p.line),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (st.failures.containsKey(s.name)) ...[Icon(Icons.error_outline, size: 14, color: p.accent), const SizedBox(width: 4)],
                  Text(s.name, style: TextStyle(fontSize: 13, color: p.ink)),
                ]),
              ),
          ]),
        ),
        if (st.failures.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text('Os marcados não responderam na última vez; os eventos deles continuam até a próxima.', style: TextStyle(fontSize: 13, color: p.muted)),
          ),
        const _Header('Sobre'),
        const _About(
          title: 'Sem conta, sem servidor',
          text: 'O Rolê junta os eventos direto dos sites de ingresso, pelo seu celular. Nada do que você faz sai dele.',
        ),
        const _About(
          title: 'Como o "Só famosos" decide',
          text: 'Muitos fãs no Deezer, ou artigo na Wikipédia sobre a pessoa, banda ou clube com muitas notícias recentes, muitos leitores ou muitos seguidores nas redes. Jogos de Grêmio e Inter sempre contam.',
        ),
      ]),
    );
  }

  static String _ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'agora há pouco';
    if (m < 60) return 'há $m min';
    if (m < 60 * 24) return 'há ${m ~/ 60} h';
    return 'há ${m ~/ (60 * 24)} dias';
  }
}

class _ThemeOption extends StatelessWidget {
  const _ThemeOption({required this.label, required this.icon, required this.on, required this.onTap});
  final String label;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? p.ink : p.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: on ? p.ink : p.line)),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Column(children: [
              Icon(icon, size: 22, color: on ? p.paper : p.ink),
              const SizedBox(height: 6),
              Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? p.paper : p.ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _About extends StatelessWidget {
  const _About({required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
        const SizedBox(height: 4),
        Text(text, style: TextStyle(color: p.muted, height: 1.4)),
      ]),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 10),
      child: Row(children: [
        Text(text.toUpperCase(), style: poster(16, p.ink, weight: FontWeight.w700, spacing: 1)),
        const SizedBox(width: 12),
        Expanded(child: Container(height: 1, color: p.line)),
      ]),
    );
  }
}
