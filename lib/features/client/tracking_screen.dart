import '../../core/design.dart';
import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../common/order_type_chip.dart';
import '../../common/chat_screen.dart';
import '../../common/scanner_screen.dart';
import '../../common/ticket_screen.dart';
import '../../data/ticket.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'order_screen.dart';
import 'rating_sheet.dart';
import 'report_screen.dart';

/// Onglet commandes : suivi de la commande en cours et historique.
class OrdersTab extends StatelessWidget {
  const OrdersTab({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final active = app.activeOrder;
    final past = app.orders.where((o) => o != active).toList().reversed.toList();
    // La dernière livraison terminée, tant qu'elle n'est pas notée.
    final lastDone = app.orders.reversed
        .where((o) => o.status == OrderStatus.delivered || o.status == OrderStatus.closed)
        .firstOrNull;
    final toRate = lastDone != null && app.canRate(lastDone) ? lastDone : null;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(active == null ? tr('Mes commandes', 'My orders') : tr('Suivi de commande', 'Order tracking')),
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (toRate != null) ...[
          RatingCard(order: toRate),
          const SizedBox(height: 14),
        ],
        if (active == null) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Text(
                tr('Suivez vos livraisons et retrouvez vos tickets.', 'Track your deliveries and find your receipts.'),
                style: const TextStyle(color: BE.muted)),
          ),
          Rise(
            child: Backdrop(
              radius: BorderRadius.circular(28),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Eyebrow(tr('En cours', 'In progress'), color: const Color(0xFF9DB6E3)),
                        const SizedBox(height: 8),
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(text: tr('Aucune commande\n', 'No order\n')),
                            TextSpan(text: tr('pour le moment.', 'for now.'), style: serif(27, color: const Color(0xFFBBD2FF))),
                          ]),
                          style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800),
                        ),
                      ]),
                    ),
                    const Floating(child: GasBottle(height: 100, tilt: .1)),
                  ]),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: BE.blue),
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OrderScreen())),
                    child: Text(tr('Commander du gaz', 'Order gas')),
                  ),
                ]),
              ),
            ),
          ),
        ] else
          _Tracking(order: active),
        if (past.isNotEmpty) ...[
          SectionTitle(tr('Historique', 'History')),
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
                    if (app.canRate(o))
                      IconButton(
                        tooltip: tr('Noter la livraison', 'Rate the delivery'),
                        icon: const Icon(Icons.star_outline_rounded, size: 20, color: BE.orange),
                        onPressed: () => RatingSheet.open(context, o),
                      ),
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
        title: confirm ? tr('Confirmer la livraison', 'Confirm delivery') : tr('Vérifier ma bouteille', 'Check my bottle'),
        hint: tr('Scannez le QR de la collerette de la bouteille reçue (ou le code-barres de votre ticket)', 'Scan the QR code on the collar of the bottle you received (or the barcode on your receipt)'),
        validator: (c) => formatFromCode(c) == null ? tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.') : null);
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
        if (context.mounted) toast(context, tr('Merci ! Livraison confirmée.', 'Thank you! Delivery confirmed.'));
      case BottleVerdict.reportWrong:
        await app.reportWrongBottle(order, code);
        if (context.mounted) toast(context, tr('Signalement envoyé. Le dispatch vous rappelle.', 'Report sent. Dispatch will call you back.'));
      case BottleVerdict.report:
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: order)));
      case BottleVerdict.rescan:
        if (context.mounted) await _scanBottle(context, confirm: confirm);
      case BottleVerdict.ok:
      case null:
        break;
    }
  }

  Future<void> _pay(BuildContext context) async {
    final app = AppScope.read(context);
    try {
      final url = await app.startOnlinePayment(order);
      if (!context.mounted) return;
      if (url == null) {
        toast(context, tr('Paiement simulé (démonstration)', 'Payment simulated (demo)'));
        return;
      }
      final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      if (!context.mounted) return;
      if (!ok) {
        toast(context, tr('Impossible d’ouvrir la page de paiement', 'Could not open the payment page'), error: true);
      } else {
        toast(context, tr('Après le paiement, revenez ici : la confirmation arrive en quelques secondes.', 'After paying, come back here: confirmation arrives within seconds.'));
      }
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message, error: true);
    }
  }

  Future<void> _cancel(BuildContext context) async {
    final app = AppScope.read(context);
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Annuler la commande ?', 'Cancel the order?')),
        content: Text(tr('${order.ref} sera annulée. Aucun paiement ne vous sera demandé.', '${order.ref} will be cancelled. You will not be asked to pay.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Garder', 'Keep'))),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: BE.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('Annuler la commande', 'Cancel order')),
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
        ? [tr('Reçue', 'Received'), tr('Prête à retirer', 'Ready for pickup'), tr('Retirée', 'Picked up')]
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
            Text(purchase ? tr('À retirer', 'To pick up') : tr('Arrivée estimée', 'Estimated arrival'), style: const TextStyle(color: Color(0xFFC7D6F3))),
            const Spacer(),
            StatusChip(o.ref, tone: ChipTone.lightBlue),
          ]),
          const SizedBox(height: 4),
          Align(alignment: Alignment.centerLeft, child: OrderTypeChip(o.type)),
          const SizedBox(height: 4),
          Text(purchase ? trv(o.slot) : hhmm(eta), style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w500)),
          Text(
              o.sync == SyncStatus.pending
                  ? tr('Commande préparée hors ligne · envoyée à la reconnexion', 'Order prepared offline · sent on reconnection')
                  : o.driverName == null
                      ? tr('Commande reçue · affectation d\'un livreur', 'Order received · assigning a driver')
                      : '${o.driverName} · ${o.status.label.toLowerCase()}',
              style: const TextStyle(color: Colors.white)),
          const SizedBox(height: 16),
          Stack(children: [
            // Ligne qui se remplit d'une étape à l'autre, du centre du premier rond au dernier.
            Positioned.fill(
              child: Align(
                alignment: Alignment.topCenter,
                child: FractionallySizedBox(
                  widthFactor: (shown - 1) / shown,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: currentShown / (shown - 1)),
                      duration: motion(context, 600),
                      curve: Curves.easeInOut,
                      builder: (_, v, __) => ThinBar(v, color: Colors.white, height: 4, background: Colors.white24),
                    ),
                  ),
                ),
              ),
            ),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (var i = 0; i < shown; i++)
                Expanded(
                  child: Column(children: [
                    _stepDot(
                      current: i == currentShown,
                      key: ValueKey('step-$i-${i == currentShown}'),
                      child: AnimatedContainer(
                        duration: motion(context, 400),
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          // Fond opaque : la ligne ne doit pas se voir à travers.
                          color: i <= currentShown ? Colors.white : Color.alphaBlend(Colors.white24, BE.blue),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(purchase ? purchaseIcons[i] : icons[i],
                            size: 20, color: i <= currentShown ? BE.blue : Colors.white70),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(labels[i],
                        textAlign: TextAlign.center,
                        style: TextStyle(color: i <= currentShown ? Colors.white : Colors.white60, fontSize: 12)),
                  ]),
                ),
            ]),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      if (o.canPayOnline)
        BeCard(
          child: Row(children: [
            const Icon(Icons.account_balance_wallet_outlined, color: BE.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Payer maintenant', 'Pay now'), style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${gnf(o.total)} GNF · ${o.payment.label}', style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              ]),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => _pay(context),
              child: Text(tr('Payer', 'Pay')),
            ),
          ]),
        )
      else if (o.paid)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Align(alignment: Alignment.centerLeft, child: StatusChip(tr('Payée', 'Paid'), tone: ChipTone.green, icon: Icons.check_circle_outline)),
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
                          title: tr('${o.driverName!.split(' ').first} · votre livreur', '${o.driverName!.split(' ').first} · your driver'),
                          subtitle: tr('Commande ${o.ref} · ${o.status.label.toLowerCase()}', 'Order ${o.ref} · ${o.status.label.toLowerCase()}'),
                          notice: tr('Discussion ouverte pendant la livraison. Votre numéro reste masqué.', 'Chat open during the delivery. Your number stays hidden.'),
                          initial: MockData.driverChat,
                          thread: 'order:${o.ref}',
                          quickReplies: [tr('J\'arrive', 'On my way'), tr('Je ne suis pas là', 'I am not there'), tr('Signaler un problème', 'Report a problem')],
                        )))),
          ]),
        ),
      const SizedBox(height: 10),
      if (hasBottle && !purchase) ...[
        BeCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('À votre porte, devant vous', 'At your door, in front of you'), style: const TextStyle(color: BE.muted)),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _Promise(Icons.monitor_weight_outlined, tr('Pesée de la bouteille', 'Bottle weighing'))),
              Expanded(child: _Promise(Icons.shield_outlined, tr('Contrôle du détendeur', 'Regulator check'))),
              Expanded(child: _Promise(Icons.receipt_long_outlined, tr('Ticket dans l\'application', 'Receipt in the app'))),
            ]),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        child: Column(children: [
          KeyValue('Type', o.type.label),
          KeyValue(o.type.isGas ? tr('Bouteille', 'Bottle') : tr('Matériel', 'Equipment'), o.type.what(o.format)),
          KeyValue(purchase ? tr('Point de vente', 'Point of sale') : tr('Adresse', 'Address'), trv(o.address)),
          KeyValue(tr('Paiement', 'Payment'), o.payment.label),
          KeyValue(tr('Total', 'Total'), gnf(o.total, withUnit: true), bold: true),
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
                  Text(tr('Votre bouteille', 'Your bottle'), style: const TextStyle(color: BE.muted, fontSize: 13)),
                  Text(o.bottleCode!, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
                ]),
              ),
              if (o.scannedBottle != null && o.status == OrderStatus.closed)
                StatusChip(tr('Vérifiée', 'Verified'), tone: ChipTone.green, icon: Icons.check),
            ]),
            const SizedBox(height: 8),
            Text(
                o.status == OrderStatus.closed
                    ? tr('Vous avez scanné cette bouteille à la réception.', 'You scanned this bottle on reception.')
                    : tr('Préparée pour vous. À la livraison, scannez la collerette : le numéro doit être identique.', 'Prepared for you. On delivery, scan the collar: the number must match.'),
                style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          ]),
        ),
        const SizedBox(height: 8),
      ],
      if (hasBottle && (o.status == OrderStatus.prepared || o.status == OrderStatus.onTheWay))
        OutlinedButton.icon(
          onPressed: () => _scanBottle(context, confirm: false),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(tr('Vérifier ma bouteille', 'Check my bottle')),
        ),
      if (hasBottle && (o.status == OrderStatus.prepared || o.status == OrderStatus.onTheWay))
        const SizedBox(height: 8),
      if (o.status == OrderStatus.delivered)
        FilledButton.icon(
          onPressed: () => _scanBottle(context, confirm: true),
          icon: const Icon(Icons.qr_code_scanner),
          label: Text(tr('Scanner pour confirmer', 'Scan to confirm')),
        ),
      if (o.status == OrderStatus.delivered) const SizedBox(height: 8),
      if (o.status == OrderStatus.delivered)
        OutlinedButton.icon(
          onPressed: () => TicketScreen.open(
              context, TicketData.fromOrder(o, clientName: app.session?.name)),
          icon: const Icon(Icons.receipt_long_outlined, size: 19),
          label: Text(tr('Voir le ticket', 'View receipt')),
        ),
      if (o.status == OrderStatus.delivered) const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ReportScreen(order: o))),
        child: Text(tr('Signaler un problème', 'Report a problem')),
      ),
      if (o.status.cancellable)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: BE.red),
          onPressed: () => _cancel(context),
          child: Text(tr('Annuler la commande', 'Cancel order')),
        ),
      if (app.api.isDemo && o.status != OrderStatus.delivered && o.sync != SyncStatus.pending)
        TextButton(
          onPressed: () => app.advanceOrderDemo(o),
          child: Text(tr('Démo : étape suivante', 'Demo: next step'), style: const TextStyle(color: BE.muted)),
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
          tr('Bonne bouteille', 'Right bottle'),
          tr('Elle correspond à la bouteille préparée pour votre commande ${order.ref}.', 'It matches the bottle prepared for your order ${order.ref}.')
        ),
      BottleCheck.mismatch => (
          Icons.close,
          BE.red,
          BE.redLight,
          tr('Ce n\'est pas la bonne bouteille', 'This is not the right bottle'),
          tr('Le numéro scanné est différent de celui de votre commande. Ne signez rien : signalez-le.', 'The scanned number differs from the one on your order. Do not sign anything: report it.')
        ),
      BottleCheck.unknown => (
          Icons.help_outline,
          BE.orange,
          BE.orangeLight,
          tr('Impossible de vérifier', 'Unable to check'),
          tr('Le numéro de la bouteille préparée n\'est pas encore arrivé sur votre téléphone. Vérifiez qu\'il s\'agit bien d\'une bouteille blue energy intacte.', 'The number of the prepared bottle has not reached your phone yet. Check that it is an intact blue energy bottle.')
        ),
      BottleCheck.invalid => (
          Icons.close,
          BE.red,
          BE.redLight,
          tr('Collerette non reconnue', 'Collar not recognised'),
          tr('Ce QR n\'est pas une collerette blue energy.', 'This QR code is not a blue energy collar.')
        ),
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            SuccessPop(child: IconBubble(icon, bg: color, fg: Colors.white, size: 44)),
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
              if (order.bottleCode != null) KeyValue(tr('Commandée', 'Ordered'), order.bottleCode!),
              KeyValue(tr('Scannée', 'Scanned'), scanned, bold: true, vColor: color),
              if (check == BottleCheck.match && order.weighed != null)
                KeyValue(tr('Poids constaté', 'Measured weight'), kg(order.weighed!)),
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
        if (!confirm) return [FilledButton(onPressed: () => pick(BottleVerdict.ok), child: Text(tr('Parfait', 'Perfect')))];
        return [
          Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: BE.red, side: const BorderSide(color: BE.red)),
                onPressed: () => pick(BottleVerdict.report),
                child: Text(tr('Signaler', 'Report')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(onPressed: () => pick(BottleVerdict.confirm), child: Text(tr('Tout est correct', 'All correct'))),
            ),
          ]),
        ];
      case BottleCheck.mismatch:
        return [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: BE.red),
            onPressed: () => pick(BottleVerdict.reportWrong),
            child: Text(tr('Signaler cette bouteille', 'Report this bottle')),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: () => pick(BottleVerdict.rescan), child: Text(tr('Scanner à nouveau', 'Scan again'))),
        ];
      case BottleCheck.unknown:
        return [
          if (confirm) ...[
            FilledButton(onPressed: () => pick(BottleVerdict.confirm), child: Text(tr('Confirmer quand même', 'Confirm anyway'))),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => pick(BottleVerdict.report), child: Text(tr('Signaler un problème', 'Report a problem'))),
          ] else
            FilledButton(onPressed: () => pick(BottleVerdict.ok), child: Text(tr('Compris', 'Got it'))),
        ];
      case BottleCheck.invalid:
        return [FilledButton(onPressed: () => pick(BottleVerdict.rescan), child: Text(tr('Scanner à nouveau', 'Scan again')))];
    }
  }
}

/// Rond d'une étape du suivi ; celui de l'étape en cours bat quelques fois.
Widget _stepDot({required Key key, required bool current, required Widget child}) =>
    KeyedSubtree(key: key, child: current ? Pulse(child: child) : child);
