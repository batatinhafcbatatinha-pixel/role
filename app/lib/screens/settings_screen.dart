import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/collector.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final theme = Theme.of(context);
    final updated = st.updatedAt;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes', style: TextStyle(fontWeight: FontWeight.w700))),
      body: ListView(children: [
        const _Header('Aparência'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('Do celular'), icon: Icon(Icons.brightness_auto)),
              ButtonSegment(value: ThemeMode.light, label: Text('Claro'), icon: Icon(Icons.light_mode)),
              ButtonSegment(value: ThemeMode.dark, label: Text('Escuro'), icon: Icon(Icons.dark_mode)),
            ],
            selected: {st.themeMode},
            onSelectionChanged: (s) => st.themeMode = s.first,
          ),
        ),
        const _Header('Localização'),
        SwitchListTile(
          title: const Text('Usar minha localização'),
          subtitle: const Text('Centraliza o mapa na sua casa e ordena pelos eventos mais perto. Fica só no seu celular.'),
          value: st.useLocation,
          onChanged: st.setUseLocation,
        ),
        if (st.locationError != null)
          ListTile(
            leading: Icon(Icons.info_outline, color: theme.colorScheme.error),
            title: Text(st.locationError!),
            trailing: TextButton(onPressed: Geolocator.openAppSettings, child: const Text('Abrir ajustes')),
          ),
        const _Header('Eventos'),
        ListTile(
          leading: const Icon(Icons.sync),
          title: Text(st.refreshing ? 'Atualizando…' : 'Atualizar agora'),
          subtitle: Text(updated == null ? 'Ainda não atualizado' : 'Última vez: ${_ago(updated)}. O app atualiza sozinho ao abrir.'),
          enabled: !st.refreshing,
          onTap: st.refresh,
        ),
        ListTile(
          leading: const Icon(Icons.public),
          title: const Text('Sites consultados'),
          subtitle: Text([
            for (final s in allSources) '${s.name}${st.failures.containsKey(s.name) ? ' (falhou na última vez)' : ''}',
          ].join(', ')),
        ),
        const _Header('Sobre'),
        const ListTile(
          leading: Icon(Icons.lock_outline),
          title: Text('Sem conta, sem servidor'),
          subtitle: Text('O Rolê junta os eventos direto dos sites de ingresso, pelo seu celular. Nada do que você faz sai dele.'),
        ),
        const ListTile(
          leading: Icon(Icons.star_outline),
          title: Text('Como o "Só famosos" decide'),
          subtitle: Text('Muitos fãs no Deezer, ou artigo na Wikipédia sobre a pessoa, banda ou clube com muitas notícias recentes, muitos leitores ou muitos seguidores nas redes. Jogos de Grêmio e Inter sempre contam.'),
        ),
      ]),
    );
  }

  static String _ago(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'agora';
    if (m < 60) return 'há $m min';
    if (m < 60 * 24) return 'há ${m ~/ 60} h';
    return 'há ${m ~/ (60 * 24)} dias';
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700)),
      );
}
