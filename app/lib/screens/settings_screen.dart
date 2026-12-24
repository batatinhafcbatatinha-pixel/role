import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../app_state.dart';
import '../data/collector.dart';
import '../theme.dart';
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
        const _Header('Cidade'),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
          title: Text(st.city.label, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('Eventos, cinema e mapa desta cidade', style: TextStyle(color: p.muted)),
          trailing: Icon(Icons.chevron_right, color: p.muted),
          onTap: () => pickCity(context),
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
              Icon(Icons.info_outline, size: 18, color: p.muted),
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
            updated == null ? 'Ainda não atualizado' : 'Última vez ${_ago(updated)}. Atualiza sozinho uma vez por dia, quando você abre o app.',
            style: TextStyle(color: p.muted),
          ),
          trailing: st.refreshing
              ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.ink))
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
                  border: Border.all(color: st.failures.containsKey(s.name) ? const Color(0xFFD32F2F) : p.line),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (st.failures.containsKey(s.name)) ...[Icon(Icons.error_outline, size: 14, color: const Color(0xFFD32F2F)), const SizedBox(width: 4)],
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
        const _Header('Requisições'),
        _Requests(st.requests),
        const _Header('Sobre'),
        const _About(
          title: 'Sem conta, sem servidor',
          text: 'O Rolê junta os eventos direto dos sites de ingresso, pelo seu celular. Nada do que você faz sai dele.',
        ),
        const _About(
          title: 'Como o "Só famosos" decide',
          text: 'Muitos fãs no Deezer, ou artigo na Wikipédia sobre a pessoa, banda ou clube com muitas notícias recentes, muitos leitores ou muitos seguidores nas redes. Jogos dos grandes clubes sempre contam.',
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

/// What the app asked of each site since it opened: count, failures, data and time.
class _Requests extends StatelessWidget {
  const _Requests(this.log);
  final List<({DateTime at, String method, String host, String path, int status, int ms, int bytes})> log;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    if (log.isEmpty) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
        child: Text('Nenhuma desde que o app abriu: os eventos vieram do que estava guardado.', style: TextStyle(color: p.muted, height: 1.4)),
      );
    }
    final byHost = <String, ({int n, int failed, int bytes})>{};
    for (final h in log) {
      final host = h.host.replaceFirst(RegExp(r'^www\.'), '');
      final o = byHost[host] ?? (n: 0, failed: 0, bytes: 0);
      byHost[host] = (n: o.n + 1, failed: o.failed + (h.status == 0 || h.status >= 400 ? 1 : 0), bytes: o.bytes + h.bytes);
    }
    final hosts = byHost.entries.toList()..sort((a, b) => b.value.n.compareTo(a.value.n));
    final total = log.fold(0, (a, h) => a + h.bytes);
    final failed = log.where((h) => h.status == 0 || h.status >= 400).length;
    String mb(int b) => b < 1 << 20 ? '${(b / 1024).round()} KB' : '${(b / (1 << 20)).toStringAsFixed(1).replaceAll('.', ',')} MB';
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 20),
        childrenPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
        iconColor: p.ink,
        collapsedIconColor: p.muted,
        title: Text('${log.length} desde que o app abriu', style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
        subtitle: Text('${mb(total)} baixados${failed > 0 ? ' · $failed sem resposta ou com erro' : ''}', style: TextStyle(color: p.muted)),
        children: [
          for (final h in hosts)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(child: Text(h.key, style: TextStyle(fontSize: 13.5, color: p.ink), overflow: TextOverflow.ellipsis)),
                if (h.value.failed > 0) Text('${h.value.failed} erro${h.value.failed > 1 ? 's' : ''}  ', style: TextStyle(fontSize: 12.5, color: const Color(0xFFD32F2F))),
                Text('${mb(h.value.bytes)}  ', style: TextStyle(fontSize: 12.5, color: p.muted)),
                SizedBox(width: 38, child: Text('${h.value.n}', textAlign: TextAlign.right, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink))),
              ]),
            ),
        ],
      ),
    );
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
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 6),
      child: Text(text, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: p.muted)),
    );
  }
}
