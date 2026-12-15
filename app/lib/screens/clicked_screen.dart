import 'package:flutter/material.dart';

import '../app_state.dart';
import '../widgets/event_card.dart';

/// Events the person clicked to buy, coming ones only.
class ClickedScreen extends StatelessWidget {
  const ClickedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final st = AppScope.of(context);
    final list = st.clicked;
    return Scaffold(
      appBar: AppBar(title: const Text('Meus clicados', style: TextStyle(fontWeight: FontWeight.w700))),
      body: list.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text('Os eventos em que você tocar em Comprar aparecem aqui, até o dia do evento.', textAlign: TextAlign.center),
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: list.length,
              itemBuilder: (_, i) => Dismissible(
                key: ValueKey(list[i].id),
                direction: DismissDirection.endToStart,
                background: Container(
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: const Icon(Icons.delete_outline),
                ),
                onDismissed: (_) => st.forgetClicked(list[i]),
                child: EventCard(list[i]),
              ),
            ),
    );
  }
}
