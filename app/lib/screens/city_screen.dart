import 'package:flutter/material.dart';

import '../app_state.dart';
import '../data/place.dart';
import '../theme.dart';

/// Picks the city: a search over every Brazilian municipality (capitals first when nothing is
/// typed), and "where I am" when location is on.
Future<void> pickCity(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CityScreen()));

class CityScreen extends StatefulWidget {
  const CityScreen({super.key});

  @override
  State<CityScreen> createState() => _CityScreenState();
}

class _CityScreenState extends State<CityScreen> {
  List<City>? _all;
  String _query = '';
  City? _here;

  @override
  void initState() {
    super.initState();
    final st = AppScope.read(context);
    st.cities().then((c) {
      if (mounted) setState(() => _all = c);
    });
    st.cityHere().then((c) {
      if (mounted) setState(() => _here = c);
    });
  }

  Future<void> _choose(City c) async {
    final st = AppScope.read(context);
    Navigator.of(context).pop();
    await st.setCity(c);
  }

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final p = Palette.of(context);
    final all = _all;
    final list = all == null ? const <City>[] : searchCities(all, _query);
    return Scaffold(
      appBar: AppBar(title: const Text('Cidade'), centerTitle: false),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            textInputAction: TextInputAction.search,
            onChanged: (t) => setState(() => _query = t),
            decoration: InputDecoration(
              hintText: 'Buscar cidade',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: p.field,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
        ),
        Expanded(
          child: all == null
              ? const Center(child: CircularProgressIndicator())
              // an iPhone's keyboard has no key to close it: dragging the list does
              : ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
                  if (_query.isEmpty && _here != null)
                    ListTile(
                      leading: Icon(Icons.my_location, color: p.ink),
                      title: Text(_here!.label, style: const TextStyle(fontWeight: FontWeight.w600)),
                      subtitle: const Text('Onde você está'),
                      onTap: () => _choose(_here!),
                    ),
                  if (_query.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                      child: Text('Capitais', style: TextStyle(fontWeight: FontWeight.w600, color: p.muted)),
                    ),
                  for (final c in list)
                    ListTile(
                      title: Text(c.name, style: TextStyle(fontWeight: c == st.city ? FontWeight.w700 : FontWeight.w500)),
                      subtitle: Text(c.state, style: TextStyle(color: p.muted)),
                      trailing: c == st.city ? Icon(Icons.check, color: p.ink) : null,
                      onTap: () => _choose(c),
                    ),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text('Nenhuma cidade com esse nome.', textAlign: TextAlign.center, style: TextStyle(color: p.muted)),
                    ),
                ]),
        ),
      ]),
    );
  }
}
