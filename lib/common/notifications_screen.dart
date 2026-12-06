import 'package:flutter/material.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/widgets.dart';
import '../data/models.dart';
import '../state/app_state.dart';

/// Icône et couleurs d'une notification selon sa nature.
({IconData icon, Color bg, Color fg}) notifStyle(NotifKind k) {
  const blue = (bg: BE.blueLight, fg: BE.blue);
  const green = (bg: BE.greenLight, fg: BE.green);
  const red = (bg: BE.redLight, fg: BE.red);
  const orange = (bg: BE.orangeLight, fg: BE.orange);
  final (icon, tone) = switch (k) {
    NotifKind.orderQueued => (Icons.schedule_send_outlined, orange),
    NotifKind.orderConfirmed => (Icons.check_circle_outline, green),
    NotifKind.orderAssigned => (Icons.person_pin_circle_outlined, blue),
    NotifKind.orderPrepared => (Icons.inventory_2_outlined, blue),
    NotifKind.orderOnTheWay => (Icons.local_shipping_outlined, blue),
    NotifKind.orderDelivered => (Icons.home_outlined, green),
    NotifKind.orderClosed => (Icons.verified_outlined, green),
    NotifKind.orderCancelled => (Icons.cancel_outlined, red),
    NotifKind.orderFailed => (Icons.report_gmailerrorred_outlined, red),
    NotifKind.courseAssigned => (Icons.assignment_outlined, blue),
    NotifKind.courseCancelled => (Icons.assignment_late_outlined, red),
    NotifKind.courseDone => (Icons.task_alt, green),
    NotifKind.courseFailed => (Icons.undo, orange),
    NotifKind.saleRejected => (Icons.block, red),
    NotifKind.saleDone => (Icons.point_of_sale, green),
    NotifKind.lowStock => (Icons.inventory_outlined, orange),
    NotifKind.restockOnTheWay => (Icons.local_shipping_outlined, blue),
    NotifKind.restockReceived => (Icons.move_to_inbox_outlined, green),
    NotifKind.restockRequested => (Icons.outbox_outlined, blue),
    NotifKind.equipmentReported => (Icons.build_outlined, orange),
    NotifKind.dayClosed => (Icons.lock_clock_outlined, blue),
    NotifKind.stockGap => (Icons.balance_outlined, orange),
    NotifKind.siteOrder => (Icons.local_shipping_outlined, blue),
    NotifKind.message => (Icons.chat_bubble_outline, blue),
    NotifKind.syncDone => (Icons.cloud_done_outlined, green),
    NotifKind.offline => (Icons.cloud_off_outlined, orange),
    NotifKind.info => (Icons.notifications_none, blue),
  };
  return (icon: icon, bg: tone.bg, fg: tone.fg);
}

String notifTime(DateTime at, [DateTime? now]) {
  final n = now ?? DateTime.now();
  final diff = n.difference(at);
  if (diff.inMinutes < 1) return 'À l\'instant';
  if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(at.year, at.month, at.day);
  final days = today.difference(day).inDays;
  if (days == 0) return 'Aujourd\'hui · ${hhmm(at)}';
  if (days == 1) return 'Hier · ${hhmm(at)}';
  return '${dayMonth(at)} · ${hhmm(at)}';
}

String _section(DateTime at) {
  final n = DateTime.now();
  final days = DateTime(n.year, n.month, n.day).difference(DateTime(at.year, at.month, at.day)).inDays;
  if (days <= 0) return 'Aujourd\'hui';
  if (days == 1) return 'Hier';
  return 'Plus ancien';
}

void openNotifications(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const NotificationsScreen()));
}

/// Cloche d'en-tête avec la pastille des notifications non lues.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, this.dark = false});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final unread = AppScope.of(context).unreadCount;
    return Semantics(
      label: unread == 0 ? 'Notifications' : 'Notifications, $unread non lues',
      button: true,
      child: Stack(clipBehavior: Clip.none, children: [
        RoundIconButton(unread > 0 ? Icons.notifications : Icons.notifications_none,
            dark: dark, onTap: () => openNotifications(context)),
        if (unread > 0)
          Positioned(
            right: -3,
            top: -3,
            child: IgnorePointer(
              child: Container(
                constraints: const BoxConstraints(minWidth: 18),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: BE.red,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: dark ? BE.blueDeep : Colors.white, width: 1.5),
                ),
                child: Text(unread > 9 ? '9+' : '$unread',
                    style: const TextStyle(
                        color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700, height: 1)),
              ),
            ),
          ),
      ]),
    );
  }
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  String _hint(Role? r) => switch (r) {
        Role.driver => 'nouvelle course, course annulée, message du dispatch, envois synchronisés',
        Role.vendor => 'réassort en route, vente refusée, stock bas, écart de stock',
        _ => 'commande confirmée, livreur affecté, livraison, annulation',
      };

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final list = app.notifications;
    final unread = app.unreadCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (unread > 0)
            IconButton(
              tooltip: 'Tout marquer comme lu',
              icon: const Icon(Icons.done_all),
              onPressed: app.markAllRead,
            ),
          if (list.isNotEmpty)
            PopupMenuButton<String>(
              onSelected: (_) => app.clearNotifications(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'clear', child: Text('Tout effacer'))],
            ),
        ],
      ),
      body: list.isEmpty
          ? _Empty(hint: _hint(app.session?.role), demo: app.api.isDemo, onDemo: app.simulateEvent)
          : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 28), children: [
              const OfflineBanner(),
              ..._grouped(context, app, list),
              if (app.api.isDemo)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: app.simulateEvent,
                      icon: const Icon(Icons.bolt, size: 18),
                      label: const Text('Démo : simuler un événement'),
                      style: TextButton.styleFrom(foregroundColor: BE.muted),
                    ),
                  ),
                ),
            ]),
    );
  }

  List<Widget> _grouped(BuildContext context, AppState app, List<AppNotification> list) {
    final out = <Widget>[];
    String? current;
    for (final n in list) {
      final s = _section(n.at);
      if (s != current) {
        current = s;
        out.add(Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 8),
          child: Text(s, style: const TextStyle(fontSize: 13, color: BE.muted, fontWeight: FontWeight.w500)),
        ));
      }
      out.add(Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: _Item(n: n, app: app),
      ));
    }
    return out;
  }
}

class _Item extends StatelessWidget {
  const _Item({required this.n, required this.app});
  final AppNotification n;
  final AppState app;

  @override
  Widget build(BuildContext context) {
    final st = notifStyle(n.kind);
    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => app.removeNotification(n),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        decoration: BoxDecoration(color: BE.redLight, borderRadius: BorderRadius.circular(18)),
        child: const Icon(Icons.delete_outline, color: BE.red),
      ),
      child: BeCard(
        onTap: () => app.markRead(n),
        color: n.read ? Colors.white : const Color(0xFFF3F7FE),
        borderColor: n.read ? BE.border : const Color(0xFFD3E0F8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          IconBubble(st.icon, size: 40, bg: st.bg, fg: st.fg),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(n.title,
                  style: TextStyle(fontSize: 15, fontWeight: n.read ? FontWeight.w500 : FontWeight.w700)),
              if (n.body.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(n.body, style: const TextStyle(fontSize: 13.5, color: BE.muted, height: 1.35)),
              ],
              const SizedBox(height: 6),
              Row(children: [
                Text(notifTime(n.at), style: const TextStyle(fontSize: 12, color: BE.faint)),
                if (n.ref != null) ...[
                  const SizedBox(width: 8),
                  StatusChip(n.ref!, tone: ChipTone.grey),
                ],
              ]),
            ]),
          ),
          if (!n.read)
            Container(
              margin: const EdgeInsets.only(left: 8, top: 4),
              width: 9,
              height: 9,
              decoration: const BoxDecoration(color: BE.blue, shape: BoxShape.circle),
            ),
        ]),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.hint, required this.demo, required this.onDemo});
  final String hint;
  final bool demo;
  final VoidCallback onDemo;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 36),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const IconBubble(Icons.notifications_none, size: 72),
            const SizedBox(height: 18),
            const Text('Aucune notification',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            Text('Vous serez prévenu ici : $hint.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: BE.muted, height: 1.4)),
            if (demo) ...[
              const SizedBox(height: 18),
              TextButton.icon(
                onPressed: onDemo,
                icon: const Icon(Icons.bolt, size: 18),
                label: const Text('Démo : simuler un événement'),
              ),
            ],
          ]),
        ),
      );
}
