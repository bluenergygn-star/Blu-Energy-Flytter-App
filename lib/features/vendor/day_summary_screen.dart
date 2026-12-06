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
      appBar: AppBar(title: const Text('Bilan du jour'), actions: const [
        Padding(padding: EdgeInsets.only(right: 12), child: SyncBadge()),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: BE.blue, borderRadius: BorderRadius.circular(20)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Encaissé aujourd\'hui', style: TextStyle(color: Color(0xFFC7D6F3))),
            const SizedBox(height: 4),
            Text(gnf(app.revenueToday, withUnit: true),
                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w500)),
            Text(
                '${today.length} ventes · ${app.emptiesToday} échanges · ${firsts.length} premières bouteilles',
                style: const TextStyle(color: Color(0xFFC7D6F3), fontSize: 13)),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _box('Espèces à remettre', gnf(cash))),
          const SizedBox(width: 10),
          Expanded(child: _box('Mobile money', gnf(mobile))),
        ]),
        const SizedBox(height: 10),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(children: [
            KeyValue('Consignes encaissées', gnf(deposits)),
            KeyValue('Ventes en attente d\'envoi', '${app.pendingSales}',
                vColor: app.pendingSales > 0 ? BE.orange : BE.green),
            KeyValue('Stock 6 kg', '${app.stock.full6} pleines · ${app.stock.empty6} vides'),
            KeyValue('Stock 12,5 kg', '${app.stock.full12} pleines · ${app.stock.empty12} vides'),
          ]),
        ),
        const SizedBox(height: 12),
        const Text(
          'À la clôture, le stock compté est comparé aux ventes scannées par le dashboard.',
          textAlign: TextAlign.center,
          style: TextStyle(color: BE.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            final ok = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('Clôturer la journée ?'),
                content: Text('Espèces à remettre : ${gnf(cash, withUnit: true)}.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Annuler')),
                  TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Clôturer')),
                ],
              ),
            );
            if (ok != true) return;
            await app.closeDay();
            if (context.mounted) {
              toast(context,
                  app.online ? 'Journée clôturée et envoyée' : 'Clôture gardée, envoyée au retour du réseau');
              Navigator.pop(context);
            }
          },
          child: const Text('Clôturer la journée'),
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
