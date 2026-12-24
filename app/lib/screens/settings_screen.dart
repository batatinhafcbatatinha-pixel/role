import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/collector.dart';
import '../theme.dart';
import '../widgets/update_tile.dart';
import 'city_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final updated = st.updatedAt;
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes'), centerTitle: false),
      body: ListView(padding: const EdgeInsets.only(bottom: 24), children: [
        const _Header('Aparência'),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: _ThemePicker(value: st.themeMode, onChanged: (m) => st.themeMode = m),
        ),
        const _Header('Cidade'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(st.city.label, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('Eventos, cinema e mapa desta cidade', style: TextStyle(color: p.muted)),
          trailing: Icon(Icons.chevron_right, color: p.muted),
          onTap: () => pickCity(context),
        ),
        const _Header('Localização'),
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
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
            padding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
            child: Row(children: [
              Icon(Icons.info_outline, size: 18, color: p.muted),
              const SizedBox(width: 8),
              Expanded(child: Text(st.locationError!, style: TextStyle(color: p.ink))),
              TextButton(onPressed: Geolocator.openAppSettings, child: const Text('Abrir ajustes')),
            ]),
          ),
        const _Header('Eventos'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          title: Text(st.refreshing ? 'Atualizando…' : 'Atualizar agora', style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(
            updated == null ? 'Ainda não atualizado' : 'Última vez ${_ago(updated)}. Atualiza sozinho uma vez por dia, quando você abre o app.',
            style: TextStyle(color: p.muted),
          ),
          trailing: st.refreshing
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.ink))
              : Icon(Icons.refresh, color: p.ink),
          enabled: !st.refreshing,
          onTap: st.refresh,
        ),
        _Sites(failures: st.failures, log: st.requests),
        const _Header('Aplicativo'),
        const UpdateTile(),
        const _Header('Sobre'),
        const _About(
          title: 'De onde vêm os eventos',
          text: 'Seu celular lê os sites de ingresso e junta tudo aqui. O Rolê não tem conta nem vende ingresso: a compra é sempre no site.',
        ),
        const _About(
          title: 'Quem entra em "Só famosos"',
          text: 'Cada artista é comparado com os do mesmo gênero: rock com rock, humor com humor. Quem é do seu estado entra com menos. Vale o número de fãs no Deezer e a procura na Wikipédia. Jogos dos grandes clubes sempre entram.',
        ),
      ]),
    );
  }

  static String _ago(DateTime at) {
    final m = DateTime.now().difference(at).inMinutes;
    if (m < 1) return 'agora há pouco';
    if (m < 60) return 'há $m min';
    if (m < 60 * 24) return 'há ${m ~/ 60} h';
    final d = m ~/ (60 * 24);
    return d == 1 ? 'há 1 dia' : 'há $d dias';
  }
}

/// The ticket sites read, folded: how they answered, and what each cost in requests and data since
/// the app opened. Few people need it, so one line says whether all is well.
class _Sites extends StatelessWidget {
  const _Sites({required this.failures, required this.log});
  final Map<String, String> failures;
  final List<({DateTime at, String method, String host, String path, int status, int ms, int bytes})> log;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final red = Theme.of(context).colorScheme.error;
    final byHost = <String, ({int n, int bytes})>{};
    for (final h in log) {
      final host = h.host.replaceFirst(RegExp(r'^www\.'), '');
      final o = byHost[host] ?? (n: 0, bytes: 0);
      byHost[host] = (n: o.n + 1, bytes: o.bytes + h.bytes);
    }
    final hosts = byHost.entries.toList()..sort((a, b) => b.value.n.compareTo(a.value.n));
    final total = log.fold(0, (a, h) => a + h.bytes);
    String mb(int b) => b < 1 << 20 ? '${(b / 1024).round()} KB' : '${(b / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} MB';
    final small = TextStyle(fontSize: 13, height: 1.4, color: p.muted);
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        iconColor: p.ink,
        collapsedIconColor: p.muted,
        title: Text('Sites de ingresso', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
        subtitle: Text(
          switch (failures.length) {
            0 => '${allSources.length} sites, todos funcionando',
            1 => '${failures.keys.first} não respondeu na última vez',
            final n => '$n de ${allSources.length} não responderam na última vez',
          },
          style: TextStyle(color: p.muted),
        ),
        children: [
          for (final s in allSources)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Expanded(child: Text(s.name, style: TextStyle(fontSize: 15, color: p.ink))),
                if (failures.containsKey(s.name)) Text('Não respondeu', style: TextStyle(fontSize: 13, color: red)),
              ]),
            ),
          if (failures.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('Os eventos de quem não respondeu continuam na lista até a próxima leitura.', style: small)),
          const SizedBox(height: 16),
          Text('Uso de internet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink)),
          const SizedBox(height: 2),
          Text(
            log.isEmpty ? 'Nada baixado desde que o app abriu.' : '${log.length} ${log.length == 1 ? 'pedido' : 'pedidos'} e ${mb(total)} desde que o app abriu',
            style: small,
          ),
          const SizedBox(height: 6),
          for (final h in hosts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(child: Text(h.key, style: small, overflow: TextOverflow.ellipsis)),
                Text(mb(h.value.bytes), style: small),
                SizedBox(width: 44, child: Text('${h.value.n}', textAlign: TextAlign.right, style: small.copyWith(color: p.ink))),
              ]),
            ),
        ],
      ),
    );
  }
}

/// The three appearances side by side in one well, the chosen one raised.
class _ThemePicker extends StatelessWidget {
  const _ThemePicker({required this.value, required this.onChanged});
  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(color: p.field, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        for (final (mode, label) in const [(ThemeMode.system, 'Do celular'), (ThemeMode.light, 'Claro'), (ThemeMode.dark, 'Escuro')])
          Expanded(
            child: Semantics(
              selected: value == mode,
              button: true,
              child: Material(
                color: value == mode ? p.ink : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                child: InkWell(
                  borderRadius: BorderRadius.circular(9),
                  onTap: () => onChanged(mode),
                  child: SizedBox(
                    height: 44,
                    child: Center(child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: value == mode ? p.paper : p.ink))),
                  ),
                ),
              ),
            ),
          ),
      ]),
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
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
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
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 6),
      child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.muted)),
    );
  }
}
