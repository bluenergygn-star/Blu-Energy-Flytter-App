import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/chat_screen.dart';
import '../../core/theme.dart';
import '../../data/mock_data.dart';
import 'bottle_screen.dart';
import 'depots_screen.dart';
import 'home_screen.dart';
import 'tracking_screen.dart';

/// Espace client : commander, suivre, dépôts, échanger, ma bouteille.
class ClientShell extends StatefulWidget {
  const ClientShell({super.key});
  @override
  State<ClientShell> createState() => _ClientShellState();
}

class _ClientShellState extends State<ClientShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(onDepots: () => _go(1), onTracking: () => _go(2)),
      const DepotsScreen(),
      const OrdersTab(),
      ChatScreen(
        embedded: true,
        isSupport: true,
        title: tr('Service client blue energy', 'blue energy customer service'),
        subtitle: tr('En ligne · répond en 5 min environ', 'Online · replies in about 5 min'),
        initial: MockData.supportChat,
        quickReplies: [tr('Commander du gaz', 'Order gas'), tr('Mon solde', 'My balance'), tr('Signaler une fuite', 'Report a leak'), tr('Parler à un conseiller', 'Talk to an adviser')],
      ),
      const BottleScreen(),
    ];
    return Scaffold(
      body: FadeIndexedStack(index: _index, children: pages),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(40),
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 4))],
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
            for (final (i, icon) in [
              (0, Icons.home_outlined),
              (1, Icons.place_outlined),
              (2, Icons.format_list_bulleted),
              (3, Icons.chat_bubble_outline),
              (4, Icons.person_outline),
            ])
              GestureDetector(
                onTap: () => _go(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                      color: _index == i ? BE.blue : Colors.transparent, shape: BoxShape.circle),
                  child: Icon(icon, color: _index == i ? Colors.white : BE.text),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
