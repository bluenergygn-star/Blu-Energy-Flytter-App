import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Bilan du jour du vendeur et clôture de caisse.
class DaySummaryScreen extends StatelessWidget {
  const DaySummaryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final today = app.salesToday;
    final cash = app.revenueBy((p) => p == PaymentMethod.cash);
    final mobile = app.revenueBy((p) => p != PaymentMethod.cash);
    final firsts = today.where((s) => s.type == SaleType.firstBottle).toList();
    final deposits = firsts.fold<int>(0, (sum, s) => sum + s.format.deposit);
    return Scaffold(
      appBar: AppBar(title: Text(tr('Bilan du jour', 'Day summary')), actions: const [
        Padding(padding: EdgeInsets.only(right: 12), child: SyncBadge()),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('Encaissé aujourd\'hui', 'Collected today'), style: const TextStyle(color: Color(0xFFC7D6F3))),
            const SizedBox(height: 4),
            Text(gnf(app.revenueToday, withUnit: true),
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w500)),
            Text(
                tr('${today.length} ventes · ${app.emptiesToday} échanges · ${firsts.length} premières bouteilles', '${today.length} sales · ${app.emptiesToday} exchanges · ${firsts.length} first bottles'),
                style: const TextStyle(color: Color(0xFFC7D6F3), fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _box(tr('Espèces à remettre', 'Cash to hand in'), gnf(cash))),
          const SizedBox(width: 10),
          Expanded(child: _box(tr('Mobile money', 'Mobile money'), gnf(mobile))),
        ]),
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue(tr('Consignes encaissées', 'Deposits collected'), gnf(deposits)),
            KeyValue(tr('Ventes en attente d\'envoi', 'Sales waiting to be sent'), '${app.pendingSales}',
                vColor: app.pendingSales > 0 ? BE.orange : BE.green),
            KeyValue(tr('Stock 6 kg', 'Stock 6 kg'), tr('${app.stock.full6} pleines · ${app.stock.empty6} vides', '${app.stock.full6} full · ${app.stock.empty6} empty')),
            KeyValue(tr('Stock 12,5 kg', 'Stock 12.5 kg'), tr('${app.stock.full12} pleines · ${app.stock.empty12} vides', '${app.stock.full12} full · ${app.stock.empty12} empty')),
          ]),
        ),
        const SizedBox(height: 12),
        Text(
          tr('À la clôture, le stock compté est comparé aux ventes scannées par le dashboard.', 'At closing, the dashboard compares the counted stock with the scanned sales.'),
          textAlign: TextAlign.center,
          style: const TextStyle(color: BE.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(tr('Clôturer la journée ?', 'Close the day?')),
                content: Text(tr('Espèces à remettre : ${gnf(cash, withUnit: true)}.', 'Cash to hand in: ${gnf(cash, withUnit: true)}.')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('Annuler', 'Cancel'))),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('Clôturer', 'Close'))),
                ],
              ),
            );
            if (ok != true) return;
            await app.closeDay();
            if (context.mounted) {
              toast(context,
                  app.online ? tr('Journée clôturée et envoyée', 'Day closed and sent') : tr('Clôture gardée, envoyée au retour du réseau', 'Closing saved, sent when the network returns'));
              Navigator.pop(context);
            }
          },
          child: Text(tr('Clôturer la journée', 'Close the day')),
        ),
      ]),
    );
  }

  Widget _box(String l, String v) => BeCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(l, style: const TextStyle(color: BE.muted, fontSize: 12.5)),
          const SizedBox(height: 2),
          Text(v, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w500)),
        ]),
      );
}
