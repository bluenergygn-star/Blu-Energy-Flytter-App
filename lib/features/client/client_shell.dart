import 'dart:async';

import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/chat_screen.dart';
import '../../common/client_profile_name_editor.dart';
import '../../core/theme.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final app = AppScope.read(context);
      if (app.takeClientProfileNamePrompt() &&
          app.session?.role == Role.client &&
          clientNeedsProfileName(app.session?.name)) {
        unawaited(editClientProfileName(context, app));
      }
    });
  }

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
        thread: 'support',
        title: tr('Service client blue energy', 'blue energy customer service'),
        subtitle: tr('En ligne · répond en 5 min environ',
            'Online · replies in about 5 min'),
        initial: MockData.supportChat,
        quickReplies: [
          tr('Commander du gaz', 'Order gas'),
          tr('Mon solde', 'My balance'),
          tr('Signaler une fuite', 'Report a leak'),
          tr('Parler à un conseiller', 'Talk to an adviser')
        ],
      ),
      const BottleScreen(),
    ];
    return Scaffold(
      body: FadeIndexedStack(index: _index, children: pages),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 4, 14, 10),
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
              color: BE.ink,
              borderRadius: BorderRadius.circular(40),
              boxShadow: BE.shadow),
          child:
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final (i, icon, label) in [
              (0, Icons.home_outlined, tr('Accueil', 'Home')),
              (1, Icons.place_outlined, tr('Dépôts', 'Depots')),
              (2, Icons.format_list_bulleted, tr('Commandes', 'Orders')),
              (3, Icons.chat_bubble_outline, 'Chat'),
              (4, Icons.person_outline, tr('Compte', 'Account')),
            ])
              Flexible(
                  flex: _index == i ? 1 : 0,
                  child: Semantics(
                    label: label,
                    button: true,
                    selected: _index == i,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _go(i),
                      child: AnimatedContainer(
                        duration: motion(context, 280),
                        curve: Curves.easeOutCubic,
                        height: 48,
                        padding: EdgeInsets.symmetric(
                            horizontal: _index == i ? 12 : 11),
                        decoration: BoxDecoration(
                            color:
                                _index == i ? Colors.white : Colors.transparent,
                            borderRadius: BorderRadius.circular(30)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon,
                              color: _index == i
                                  ? BE.blue
                                  : const Color(0xFF8C94A8)),
                          Flexible(
                              child: AnimatedSize(
                            duration: motion(context, 280),
                            curve: Curves.easeOutCubic,
                            child: _index == i
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 7),
                                    child: Text(label,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.fade,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: BE.ink)),
                                  )
                                : const SizedBox.shrink(),
                          )),
                        ]),
                      ),
                    ),
                  )),
          ]),
        ),
      ),
    );
  }
}
