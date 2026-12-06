import 'package:flutter/material.dart';

import '../../common/ticket_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/ticket.dart';
import '../../state/app_state.dart';
import 'order_screen.dart';

/// Ouvre l'écran de demande de recharge (format habituel déjà choisi).
Future<void> askRefill(BuildContext context) {
  final app = AppScope.read(context);
  return Navigator.of(context).push(MaterialPageRoute<GasOrder>(
      builder: (_) => OrderScreen(refill: true, initialFormat: app.usualFormat)));
}

/// Mes recharges : demander une recharge, puis retrouver toutes les précédentes.
class RefillsScreen extends StatelessWidget {
  const RefillsScreen({super.key, this.onTracking});

  /// Passe à l'onglet de suivi (depuis l'accueil). Sans lui, le bouton « Suivre » n'est pas montré.
  final VoidCallback? onTracking;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final active = app.activeOrder;
    final last = app.lastRefill;
    final history = app.refillHistory;
    final every = app.refillEveryDays;
    final next = app.nextRefillEstimate;

    return Scaffold(
      appBar: AppBar(title: const Text('Mes recharges')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        const OfflineBanner(),
        if (active != null)
          BeCard(
            color: BE.blueLight,
            borderColor: const Color(0xFFCFDDF7),
            child: Row(children: [
              const IconBubble(Icons.local_shipping_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Recharge en cours · ${active.ref}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('${active.type.what(active.format)} · ${active.status.label}',
                      style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                ]),
              ),
              if (onTracking != null)
                TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onTracking!();
                  },
                  child: const Text('Suivre'),
                ),
            ]),
          )
        else
          BeCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const IconBubble(Icons.autorenew),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Recharger mon gaz', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                    Text(
                        last == null
                            ? 'Pas encore de recharge'
                            : 'Dernière recharge le ${dayMonthYear(last.createdAt)} · ${last.format.label}',
                        style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                  ]),
                ),
              ]),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => askRefill(context),
                icon: const Icon(Icons.add),
                label: const Text('Demander une recharge'),
              ),
              if (next != null) ...[
                const SizedBox(height: 8),
                Text(
                    next.isBefore(DateTime.now())
                        ? 'D\'après vos habitudes, votre bouteille est sans doute presque vide.'
                        : 'D\'après vos habitudes, votre prochaine recharge est prévue vers le ${dayMonth(next)}.',
                    style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              ],
            ]),
          ),
        const SizedBox(height: 10),
        Row(children: [
          _Stat('${app.refillsDone.length}', 'recharge${app.refillsDone.length > 1 ? 's' : ''}'),
          const SizedBox(width: 8),
          _Stat(gnfShort(app.refillsSpent), 'GNF dépensés'),
          const SizedBox(width: 8),
          _Stat(every == null ? '—' : '$every j', 'entre deux'),
        ]),
        const SectionTitle('Historique des recharges'),
        if (history.isEmpty)
          const BeCard(
            child: Text('Vos recharges apparaîtront ici dès la première livraison.',
                style: TextStyle(color: BE.muted)),
          )
        else
          BeCard(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(children: [
              for (var i = 0; i < history.length; i++) ...[
                if (i > 0) const Divider(height: 1),
                _RefillRow(order: history[i], clientName: app.session?.name),
              ],
            ]),
          ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.value, this.label);
  final String value;
  final String label;
  @override
  Widget build(BuildContext context) => Expanded(
        child: BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          child: Column(children: [
            FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
            const SizedBox(height: 2),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: BE.muted, fontSize: 11.5)),
          ]),
        ),
      );
}

ChipTone _tone(OrderStatus s) => switch (s) {
      OrderStatus.closed => ChipTone.green,
      OrderStatus.delivered => ChipTone.lightBlue,
      OrderStatus.cancelled || OrderStatus.failed => ChipTone.red,
      _ => ChipTone.orange,
    };

class _RefillRow extends StatelessWidget {
  const _RefillRow({required this.order, this.clientName});
  final GasOrder order;
  final String? clientName;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final details = [
      o.type.label,
      dayMonthYear(o.createdAt),
      if (o.weighed != null) 'pesée ${kg(o.weighed!)}',
      if (o.bottleCode != null) o.bottleCode!,
    ].join(' · ');
    return InkWell(
      onTap: () => TicketScreen.open(context, TicketData.fromOrder(o, clientName: clientName)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          const IconBubble(Icons.receipt_long_outlined, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.type.what(o.format), style: const TextStyle(fontWeight: FontWeight.w500)),
              Text(details,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: BE.muted, fontSize: 12)),
            ]),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(gnf(o.total), style: const TextStyle(fontWeight: FontWeight.w500)),
            const SizedBox(height: 3),
            StatusChip(o.status.label, tone: _tone(o.status)),
          ]),
        ]),
      ),
    );
  }
}
