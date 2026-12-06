import 'package:flutter/material.dart';

import '../../common/order_type_chip.dart';
import '../../common/chat_screen.dart';
import '../../common/scanner_screen.dart';
import '../../common/ticket_screen.dart';
import '../../data/ticket.dart';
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
                InkWell(
                  onTap: () => TicketScreen.open(
                      context, TicketData.fromOrder(o, clientName: app.session?.name)),
                  child: Row(children: [
                    Expanded(
                      child: KeyValue('${o.ref} · ${o.type.isGas && o.type.isDelivery ? o.format.label : o.type.what(o.format)}',
                          '${o.status.label} · ${dayMonth(o.createdAt)}'),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.receipt_long_outlined, size: 18, color: BE.blue),
                  ]),
                ),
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

  /// Scanne la collerette de la bouteille reçue et la compare à celle préparée pour la commande.
  /// [confirm] : la livraison est faite, un scan correct la confirme ; sinon, simple vérification.
  Future<void> _scanBottle(BuildContext context, {required bool confirm}) async {
    final app = AppScope.read(context);
    final code = await ScannerScreen.open(context,
        title: confirm ? 'Confirmer la livraison' : 'Vérifier ma bouteille',
        hint: 'Scannez le QR de la collerette de la bouteille reçue (ou le code-barres de votre ticket)',
        validator: (c) => formatFromCode(c) == null ? 'Ce QR n\'est pas une collerette blue energy.' : null);
    if (code == null || !context.mounted) return;
    final check = app.checkOrderBottle(order, code);
    final action = await showModalBottomSheet<BottleVerdict>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => BottleVerdictSheet(order: order, scanned: code, check: check, confirm: confirm),
    );
    if (!context.mounted) return;
    switch (action) {
      case BottleVerdict.confirm:
        await app.confirmDelivery(order, scanned: code);
        if (context.mounted) toast(context, 'Merci ! Livraison confirmée.');
      case BottleVerdict.reportWrong:
        await app.reportWrongBottle(order, code);
        if (context.mounted) toast(context, 'Signalement envoyé. Le dispatch vous rappelle.');
      case BottleVerdict.report:
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: order)));
      case BottleVerdict.rescan:
        if (context.mounted) await _scanBottle(context, confirm: confirm);
      case BottleVerdict.ok:
      case null:
        break;
    }
  }

  Future<void> _cancel(BuildContext context) async {
    final app = AppScope.read(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Annuler la commande ?'),
        content: Text('${order.ref} sera annulée. Aucun paiement ne vous sera demandé.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Garder')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: BE.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Annuler la commande'),
          ),
        ],
      ),
    );
    if (yes == true) await app.cancelOrder(order);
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
    final purchase = o.type.isPurchase;
    final icons = [Icons.mail_outline, Icons.inventory_2_outlined, Icons.local_shipping_outlined, Icons.home_outlined];
    // Achat au point de vente : pas de livreur, trois étapes (reçue, prête à retirer, retirée).
    final labels = purchase
        ? ['Reçue', 'Prête à retirer', 'Retirée']
        : [for (final st in steps) st.label];
    final shown = purchase ? 3 : steps.length;
    final currentShown = purchase
        ? switch (o.status) {
            OrderStatus.received => 0,
            OrderStatus.assigned || OrderStatus.prepared || OrderStatus.onTheWay => 1,
            _ => 2,
          }
        : current;
    final purchaseIcons = [Icons.mail_outline, Icons.inventory_2_outlined, Icons.storefront_outlined];
    final hasBottle = o.type.isGas;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.schedule, color: Color(0xFFC7D6F3), size: 16),
            const SizedBox(width: 4),
            Text(purchase ? 'À retirer' : 'Arrivée estimée', style: const TextStyle(color: Color(0xFFC7D6F3))),
            const Spacer(),
            StatusChip(o.ref, tone: ChipTone.lightBlue),
          ]),
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerLeft, child: OrderTypeChip(o.type)),
          const SizedBox(height: 4),
          Text(purchase ? o.slot : hhmm(eta), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w500)),
          Text(
              o.sync == SyncStatus.pending
                  ? 'Commande préparée hors ligne · envoyée à la reconnexion'
                  : o.driverName == null
                      ? 'Commande reçue · affectation d\'un livreur'
                      : '${o.driverName} · ${o.status.label.toLowerCase()}',
              style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 16),
          Row(children: [
            for (var i = 0; i < shown; i++)
              Expanded(
                child: Column(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: i <= currentShown ? Colors.white : Colors.white.withAlpha(40),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(purchase ? purchaseIcons[i] : icons[i],
                        size: 20, color: i <= currentShown ? BE.blue : Colors.white70),
                  ),
                  const SizedBox(height: 6),
                  Text(labels[i],
                      style: TextStyle(color: i <= currentShown ? Colors.white : Colors.white60, fontSize: 12)),
                ]),
              ),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      if (o.driverName != null && !purchase)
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
      if (hasBottle && !purchase) ...[
        const BeCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('À votre porte, devant vous', style: TextStyle(color: BE.muted)),
            SizedBox(height: 10),
            Row(children: [
              Expanded(child: _Promise(Icons.monitor_weight_outlined, 'Pesée de la bouteille')),
              Expanded(child: _Promise(Icons.shield_outlined, 'Contrôle du détendeur')),
              Expanded(child: _Promise(Icons.receipt_long_outlined, 'Reçu par WhatsApp')),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          KeyValue('Type', o.type.label),
          KeyValue(o.type.isGas ? 'Bouteille' : 'Matériel', o.type.what(o.format)),
          KeyValue(purchase ? 'Point de vente' : 'Adresse', o.address),
          KeyValue('Paiement', o.payment.label),
          KeyValue('Total', gnf(o.total, withUnit: true), bold: true),
        ]),
      ),
      const SizedBox(height: 14),
      if (hasBottle &&
          o.bottleCode != null &&
          (o.status == OrderStatus.prepared ||
              o.status == OrderStatus.onTheWay ||
              o.status == OrderStatus.delivered)) ...[
        BeCard(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconBubble(Icons.inventory_2_outlined),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Votre bouteille', style: TextStyle(color: BE.muted, fontSize: 13)),
                  Text(o.bottleCode!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                ]),
              ),
              if (o.scannedBottle != null && o.status == OrderStatus.closed)
                const StatusChip('Vérifiée', tone: ChipTone.green, icon: Icons.check),
            ]),
            const SizedBox(height: 8),
            Text(
                o.status == OrderStatus.closed
                    ? 'Vous avez scanné cette bouteille à la réception.'
                    : 'Préparée pour vous. À la livraison, scannez la collerette : le numéro doit être identique.',
                style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      if (hasBottle && (o.status == OrderStatus.prepared || o.status == OrderStatus.onTheWay))
        OutlinedButton.icon(
          onPressed: () => _scanBottle(context, confirm: false),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Vérifier ma bouteille'),
        ),
      if (hasBottle && (o.status == OrderStatus.prepared || o.status == OrderStatus.onTheWay))
        const SizedBox(height: 8),
      if (o.status == OrderStatus.delivered)
        FilledButton.icon(
          onPressed: () => _scanBottle(context, confirm: true),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Scanner pour confirmer'),
        ),
      if (o.status == OrderStatus.delivered) const SizedBox(height: 8),
      if (o.status == OrderStatus.delivered)
        OutlinedButton.icon(
          onPressed: () => TicketScreen.open(
              context, TicketData.fromOrder(o, clientName: app.session?.name)),
          icon: const Icon(Icons.receipt_long_outlined, size: 19),
          label: const Text('Voir le ticket'),
        ),
      if (o.status == OrderStatus.delivered) const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: o))),
        child: const Text('Signaler un problème'),
      ),
      if (o.status.cancellable)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: BE.red),
          onPressed: () => _cancel(context),
          child: const Text('Annuler la commande'),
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

/// Ce que le client choisit après le scan.
enum BottleVerdict { ok, confirm, rescan, report, reportWrong }

/// Résultat du scan : même bouteille que celle préparée, autre bouteille, ou non vérifiable.
class BottleVerdictSheet extends StatelessWidget {
  const BottleVerdictSheet({super.key, required this.order, required this.scanned, required this.check, required this.confirm});
  final GasOrder order;
  final String scanned;
  final BottleCheck check;
  final bool confirm;

  @override
  Widget build(BuildContext context) {
    final (icon, color, bg, title, text) = switch (check) {
      BottleCheck.match => (
          Icons.check,
          BE.green,
          BE.greenLight,
          'Bonne bouteille',
          'Elle correspond à la bouteille préparée pour votre commande ${order.ref}.'
        ),
      BottleCheck.mismatch => (
          Icons.close,
          BE.red,
          BE.redLight,
          'Ce n\'est pas la bonne bouteille',
          'Le numéro scanné est différent de celui de votre commande. Ne signez rien : signalez-le.'
        ),
      BottleCheck.unknown => (
          Icons.help_outline,
          BE.orange,
          BE.orangeLight,
          'Impossible de vérifier',
          'Le numéro de la bouteille préparée n\'est pas encore arrivé sur votre téléphone. Vérifiez qu\'il s\'agit bien d\'une bouteille blue energy intacte.'
        ),
      BottleCheck.invalid => (
          Icons.close,
          BE.red,
          BE.redLight,
          'Collerette non reconnue',
          'Ce QR n\'est pas une collerette blue energy.'
        ),
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconBubble(icon, bg: color, fg: Colors.white, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                Text(text, style: const TextStyle(color: BE.muted, fontSize: 13)),
              ]),
            ),
          ]),
          const SizedBox(height: 12),
          BeCard(
            color: bg,
            borderColor: null,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: Column(children: [
              if (order.bottleCode != null) KeyValue('Commandée', order.bottleCode!),
              KeyValue('Scannée', scanned, bold: true, vColor: color),
              if (check == BottleCheck.match && order.weighed != null)
                KeyValue('Poids constaté', kg(order.weighed!)),
            ]),
          ),
          const SizedBox(height: 14),
          ..._buttons(context),
        ]),
      ),
    );
  }

  List<Widget> _buttons(BuildContext context) {
    void pick(BottleVerdict v) => Navigator.pop(context, v);
    switch (check) {
      case BottleCheck.match:
        if (!confirm) return [FilledButton(onPressed: () => pick(BottleVerdict.ok), child: const Text('Parfait'))];
        return [
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: BE.red, side: const BorderSide(color: BE.red)),
                onPressed: () => pick(BottleVerdict.report),
                child: const Text('Signaler'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(onPressed: () => pick(BottleVerdict.confirm), child: const Text('Tout est correct')),
            ),
          ]),
        ];
      case BottleCheck.mismatch:
        return [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: BE.red),
            onPressed: () => pick(BottleVerdict.reportWrong),
            child: const Text('Signaler cette bouteille'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => pick(BottleVerdict.rescan), child: const Text('Scanner à nouveau')),
        ];
      case BottleCheck.unknown:
        return [
          if (confirm) ...[
            FilledButton(onPressed: () => pick(BottleVerdict.confirm), child: const Text('Confirmer quand même')),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => pick(BottleVerdict.report), child: const Text('Signaler un problème')),
          ] else
            FilledButton(onPressed: () => pick(BottleVerdict.ok), child: const Text('Compris')),
        ];
      case BottleCheck.invalid:
        return [FilledButton(onPressed: () => pick(BottleVerdict.rescan), child: const Text('Scanner à nouveau'))];
    }
  }
}
