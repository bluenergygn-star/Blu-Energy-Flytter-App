import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/ticket_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/ticket.dart';
import '../../state/app_state.dart';
import 'clients_screen.dart';

/// Libellé court d'un moment : « Aujourd'hui 14:05 », « Hier 09:30 », « 3 déc. ».
String whenLabel(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Aujourd\'hui ${hhmm(d)}';
  if (diff == 1) return 'Hier ${hhmm(d)}';
  return dayMonth(d);
}

(ChipTone, IconData) orderTone(OrderStatus s) => switch (s) {
      OrderStatus.received => (ChipTone.lightBlue, Icons.inbox_outlined),
      OrderStatus.assigned => (ChipTone.lightBlue, Icons.person_outline),
      OrderStatus.prepared => (ChipTone.blue, Icons.inventory_2_outlined),
      OrderStatus.onTheWay => (ChipTone.orange, Icons.local_shipping_outlined),
      OrderStatus.delivered || OrderStatus.closed => (ChipTone.green, Icons.check),
      OrderStatus.failed || OrderStatus.cancelled => (ChipTone.red, Icons.block),
    };

/// Suivi des commandes des clients rattachées au site du vendeur.
class SiteOrdersScreen extends StatefulWidget {
  const SiteOrdersScreen({super.key});
  @override
  State<SiteOrdersScreen> createState() => _SiteOrdersScreenState();
}

class _SiteOrdersScreenState extends State<SiteOrdersScreen> {
  int _filter = 0; // 0 en cours, 1 terminées, 2 toutes

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = [...app.siteOrders]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final open = all.where((o) => o.open).toList();
    final closed = all.where((o) => !o.open).toList();
    final list = switch (_filter) {
      0 => open,
      1 => closed,
      _ => all,
    };
    final now = DateTime.now();
    final deliveredToday = all
        .where((o) =>
            o.done &&
            o.deliveredAt != null &&
            o.deliveredAt!.year == now.year &&
            o.deliveredAt!.month == now.month &&
            o.deliveredAt!.day == now.day)
        .length;

    return Scaffold(
      appBar: AppBar(title: const Text('Commandes'), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: () async {
          await app.refreshSiteOrders();
          await app.flush();
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const OfflineBanner(),
            Row(children: [
              _count('${open.length}', 'en cours', BE.blue),
              const SizedBox(width: 10),
              _count('$deliveredToday', 'livrées aujourd\'hui', BE.green),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoicePill(
                  label: 'En cours ${open.length}',
                  selected: _filter == 0,
                  onTap: () => setState(() => _filter = 0)),
              ChoicePill(
                  label: 'Terminées ${closed.length}',
                  selected: _filter == 1,
                  onTap: () => setState(() => _filter = 1)),
              ChoicePill(label: 'Toutes', selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
            ]),
            const SizedBox(height: 12),
            if (list.isEmpty)
              BeCard(
                  child: Text(
                      _filter == 0
                          ? 'Aucune commande en cours pour votre site.'
                          : 'Aucune commande ici.',
                      style: const TextStyle(color: BE.muted)))
            else
              for (final o in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: SiteOrderTile(order: o),
                ),
            const SizedBox(height: 4),
            const Text(
              'Le statut se met à jour tout seul. Tirez vers le bas pour actualiser.',
              textAlign: TextAlign.center,
              style: TextStyle(color: BE.muted, fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _count(String v, String l, Color c) => Expanded(
        child: BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w500, color: c)),
            Text(l, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          ]),
        ),
      );
}

/// Ligne de commande : client, référence, format, statut.
class SiteOrderTile extends StatelessWidget {
  const SiteOrderTile({super.key, required this.order});
  final SiteOrder order;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final (tone, _) = orderTone(o.status);
    return BeCard(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => SiteOrderDetailScreen(orderRef: o.ref))),
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Avatar(o.clientName, size: 42),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(o.clientName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
            Text('${o.ref} · ${o.format.label} · ${o.area}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            Text(whenLabel(o.createdAt), style: const TextStyle(color: BE.faint, fontSize: 12)),
          ]),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          StatusChip(o.status.label, tone: tone),
          const SizedBox(height: 6),
          Text(gnf(o.amount), style: const TextStyle(fontSize: 13)),
        ]),
      ]),
    );
  }
}

/// Détail d'une commande : étapes, client, livraison, ticket.
class SiteOrderDetailScreen extends StatelessWidget {
  const SiteOrderDetailScreen({super.key, required this.orderRef});
  final String orderRef;

  static const _steps = ['Reçue', 'Livreur affecté', 'Préparée', 'En route', 'Livrée'];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final matches = app.siteOrders.where((x) => x.ref == orderRef);
    if (matches.isEmpty) {
      return Scaffold(
          appBar: AppBar(title: Text(orderRef)),
          body: const Center(child: Text('Cette commande n\'existe plus.')));
    }
    final o = matches.first;
    final (tone, _) = orderTone(o.status);
    final stopped = o.step < 0;

    return Scaffold(
      appBar: AppBar(title: Text(o.ref), actions: [
        IconButton(
          tooltip: 'Ticket',
          onPressed: () => _ticket(context, o),
          icon: const Icon(Icons.receipt_long_outlined),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Row(children: [
          StatusChip(o.status.label, tone: tone),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Reçue ${whenLabel(o.createdAt)}',
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          ),
        ]),
        const SizedBox(height: 12),
        BeCard(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: stopped
              ? Row(children: [
                  const IconBubble(Icons.block, bg: BE.redLight, fg: BE.red),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                        o.status == OrderStatus.cancelled
                            ? 'Le client a annulé cette commande. Rien à préparer.'
                            : 'La livraison n\'a pas abouti. Le dispatch reprogramme.',
                        style: const TextStyle(color: BE.text)),
                  ),
                ])
              : Column(children: [
                  for (var i = 0; i < _steps.length; i++)
                    _stepRow(i, o, last: i == _steps.length - 1),
                ]),
        ),
        const SectionTitle('Client'),
        BeCard(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Avatar(o.clientName, size: 44),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(o.clientName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                if (o.clientPhone.isNotEmpty)
                  Text('+224 ${o.clientPhone}', style: const TextStyle(color: BE.muted)),
              ]),
            ),
            if (o.clientPhone.isNotEmpty)
              IconButton(
                tooltip: 'Copier le numéro',
                onPressed: () => copyClientPhone(context, o.clientPhone),
                icon: const Icon(Icons.copy_outlined, size: 20, color: BE.blue),
              ),
          ]),
        ),
        if (o.clientPhone.isNotEmpty) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => ClientDetailScreen(phone: o.clientPhone))),
            icon: const Icon(Icons.person_search_outlined),
            label: const Text('Voir la fiche client'),
          ),
        ],
        const SectionTitle('Livraison'),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue('Quartier', o.area.isEmpty ? '—' : o.area),
            if (o.landmark.isNotEmpty) KeyValue('Repère', o.landmark),
            KeyValue('Créneau', o.slot.isEmpty ? '—' : o.slot),
            KeyValue('Livreur', o.driverName ?? 'pas encore affecté'),
          ]),
        ),
        const SectionTitle('Commande'),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue('Bouteille', 'Recharge ${o.format.label}'),
            if (o.bottleCode != null) KeyValue('Numéro de série', o.bottleCode!),
            if (o.weighed != null) KeyValue('Poids constaté', kg(o.weighed!)),
            KeyValue('Paiement', o.payment.label),
            const Divider(height: 10),
            KeyValue('Total', gnf(o.amount, withUnit: true), bold: true),
          ]),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () => _ticket(context, o),
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(o.done ? 'Voir et imprimer le ticket' : 'Voir le bon de commande'),
        ),
      ]),
    );
  }

  Widget _stepRow(int i, SiteOrder o, {required bool last}) {
    final done = i < o.step || (o.step == 4 && i == 4);
    final current = i == o.step && o.step < 4;
    final color = done ? BE.green : (current ? BE.blue : BE.faint);
    String? time;
    if (i == 0) time = hhmm(o.createdAt);
    if (i == 4 && o.deliveredAt != null) time = hhmm(o.deliveredAt!);
    return IntrinsicHeight(
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          width: 28,
          child: Column(children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: done ? BE.green : (current ? BE.blue : Colors.white),
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 2),
              ),
              child: done
                  ? const Icon(Icons.check, size: 14, color: Colors.white)
                  : (current
                      ? const Icon(Icons.circle, size: 8, color: Colors.white)
                      : null),
            ),
            if (!last)
              Expanded(child: Container(width: 2, color: done ? BE.green : BE.border)),
          ]),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(children: [
              Expanded(
                child: Text(_steps[i],
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: current ? FontWeight.w600 : FontWeight.w400,
                        color: done || current ? BE.text : BE.muted)),
              ),
              if (time != null) Text(time, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            ]),
          ),
        ),
      ]),
    );
  }

  void _ticket(BuildContext context, SiteOrder o) {
    final app = AppScope.read(context);
    TicketScreen.open(context, TicketData.fromSiteOrder(o, siteName: app.site.name));
  }
}

/// Copie un numéro de client dans le presse-papiers.
void copyClientPhone(BuildContext context, String phone) {
  Clipboard.setData(ClipboardData(text: '+224$phone'));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text('Numéro copié')));
}
