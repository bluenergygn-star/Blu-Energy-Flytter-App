import 'package:flutter/material.dart';

import '../../common/chat_screen.dart';
import '../../common/scanner_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'order_screen.dart';
import 'report_screen.dart';

/// Onglet commandes : suivi de la commande en cours et historique.
class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final active = app.activeOrder;
    final past = app.orders.where((o) => o != active).toList().reversed.toList();
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(active == null ? 'Mes commandes' : 'Suivi de commande'),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (active == null) ...[
          const BeCard(
            child: Text('Aucune commande en cours.', style: TextStyle(color: BE.muted)),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OrderScreen())),
            child: const Text('Commander du gaz'),
          ),
        ] else
          _Tracking(order: active),
        if (past.isNotEmpty) ...[
          const SectionTitle('Historique'),
          BeCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              for (final o in past)
                KeyValue('${o.ref} · ${o.format.label}', '${o.status.label} · ${dayMonth(o.createdAt)}'),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Tracking extends StatelessWidget {
  const _Tracking({required this.order});
  final GasOrder order;

  Future<void> _confirmScan(BuildContext context) async {
    final app = AppScope.read(context);
    final code = await ScannerScreen.open(context,
        title: 'Confirmer la livraison',
        hint: 'Scannez le QR de la collerette blue energy',
        validator: (c) {
          if (formatFromCode(c) == null) return 'Ce QR n\'est pas une collerette blue energy.';
          if (order.bottleCode != null && c != order.bottleCode) {
            return 'Ce n\'est pas la bouteille de votre commande (${order.bottleCode}).';
          }
          return null;
        });
    if (code == null || !context.mounted) return;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const IconBubble(Icons.check, bg: BE.green, fg: Colors.white, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Bouteille reconnue', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                Text('Elle correspond à votre commande ${order.ref}', style: const TextStyle(color: BE.muted)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          BeCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              KeyValue('Bouteille', code),
              KeyValue('Poids constaté', kg(order.weighed ?? order.format.weight)),
              const KeyValue('Collerette', 'intacte'),
            ]),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: BE.red, side: const BorderSide(color: BE.red)),
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Signaler'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Tout est correct')),
            ),
          ]),
        ]),
      ),
    );
    if (!context.mounted) return;
    if (ok == true) {
      app.confirmDelivery(order);
      toast(context, 'Merci ! Livraison confirmée.');
    } else if (ok == false) {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: order)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final o = order;
    final steps = [OrderStatus.received, OrderStatus.prepared, OrderStatus.onTheWay, OrderStatus.delivered];
    final current = switch (o.status) {
      OrderStatus.received || OrderStatus.assigned => 0,
      OrderStatus.prepared => 1,
      OrderStatus.onTheWay => 2,
      _ => 3,
    };
    final eta = o.createdAt.add(const Duration(minutes: 90));
    final icons = [Icons.mail_outline, Icons.inventory_2_outlined, Icons.local_shipping_outlined, Icons.home_outlined];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.schedule, color: Color(0xFFC7D6F3), size: 16),
            const SizedBox(width: 4),
            const Text('Arrivée estimée', style: TextStyle(color: Color(0xFFC7D6F3))),
            const Spacer(),
            StatusChip(o.ref, tone: ChipTone.lightBlue),
          ]),
          Text(hhmm(eta), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w500)),
          Text(
              o.sync == SyncStatus.pending
                  ? 'Commande préparée hors ligne · envoyée à la reconnexion'
                  : o.driverName == null
                      ? 'Commande reçue · affectation d\'un livreur'
                      : '${o.driverName} · ${o.status.label.toLowerCase()}',
              style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 16),
          Row(children: [
            for (var i = 0; i < steps.length; i++)
              Expanded(
                child: Column(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: i <= current ? Colors.white : Colors.white.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icons[i], size: 20, color: i <= current ? BE.blue : Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Text(steps[i].label,
                      style: TextStyle(color: i <= current ? Colors.white : Colors.white60, fontSize: 12)),
                ]),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      if (o.driverName != null)
        BeCard(
          child: Row(children: [
            Avatar(o.driverName!, size: 44, online: true),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.driverName!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                const Text('Agent 017 · tricycle 05', style: TextStyle(color: BE.muted, fontSize: 12.5)),
              ]),
            ),
            RoundIconButton(Icons.chat_bubble_outline,
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChatScreen(
                          title: '${o.driverName!.split(' ').first} · votre livreur',
                          subtitle: 'Commande ${o.ref} · ${o.status.label.toLowerCase()}',
                          notice: 'Discussion ouverte pendant la livraison. Votre numéro reste masqué.',
                          initial: MockData.driverChat,
                          quickReplies: const ['J\'arrive', 'Je ne suis pas là', 'Signaler un problème'],
                        )))),
            const SizedBox(width: 8),
            Material(
              color: BE.blue,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => toast(context, 'Appel masqué vers le livreur…'),
                child: const SizedBox(width: 40, height: 40, child: Icon(Icons.call, color: Colors.white, size: 19)),
              ),
            ),
          ]),
        ),
      const SizedBox(height: 10),
      BeCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('À votre porte, devant vous', style: TextStyle(color: BE.muted)),
          const SizedBox(height: 10),
          Row(children: const [
            Expanded(child: _Promise(Icons.monitor_weight_outlined, 'Pesée de la bouteille')),
            Expanded(child: _Promise(Icons.shield_outlined, 'Contrôle du détendeur')),
            Expanded(child: _Promise(Icons.receipt_long_outlined, 'Reçu par WhatsApp')),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          KeyValue('Adresse', o.address),
          KeyValue('Paiement', o.payment.label),
          KeyValue('Total', gnf(o.total, withUnit: true), bold: true),
        ]),
      ),
      const SizedBox(height: 14),
      if (o.status == OrderStatus.delivered)
        FilledButton.icon(
          onPressed: () => _confirmScan(context),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scanner pour confirmer'),
        ),
      if (o.status == OrderStatus.delivered) const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: o))),
        child: const Text('Signaler un problème'),
      ),
      if (app.api.isDemo && o.status != OrderStatus.delivered && o.sync != SyncStatus.pending)
        TextButton(
          onPressed: () => app.advanceOrderDemo(o),
          child: const Text('Démo : étape suivante', style: TextStyle(color: BE.muted)),
        ),
    ]);
  }
}

class _Promise extends StatelessWidget {
  const _Promise(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 3),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        decoration: BoxDecoration(color: BE.bg, borderRadius: BorderRadius.circular(12)),
        child: Column(children: [
          Icon(icon, color: BE.blue),
          const SizedBox(height: 4),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11.5)),
        ]),
      );
}
