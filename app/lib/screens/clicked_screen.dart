import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../widgets/event_card.dart';

/// Events the person clicked to buy, coming ones only.
class ClickedScreen extends StatelessWidget {
  const ClickedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.clicked;
    final p = Palette.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Clicados'), centerTitle: false),
      body: list.isEmpty
          ? Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 80),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.bookmark_border, size: 30, color: p.muted),
                const SizedBox(height: 12),
                Text('Nenhum evento ainda', style: bold(18, p.ink)),
                const SizedBox(height: 6),
                Text('Os eventos em que você tocar em Comprar ficam aqui até o dia do evento.', textAlign: TextAlign.center, style: TextStyle(fontSize: 15, height: 1.4, color: p.muted)),
              ]),
            )
          : ListView.builder(
              padding: const EdgeInsets.only(top: 8),
              itemCount: list.length,
              itemBuilder: (_, i) => Dismissible(
                key: ValueKey(list[i].id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: Icon(Icons.delete_outline, color: p.muted),
                ),
                onDismissed: (_) => st.forgetClicked(list[i]),
                child: EventCard(list[i]),
              ),
            ),
    );
  }
}
