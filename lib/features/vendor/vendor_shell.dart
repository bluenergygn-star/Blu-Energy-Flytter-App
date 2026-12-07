import '../../core/animations.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/profile_screen.dart';
import '../../common/scanner_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'clients_screen.dart';
import 'day_summary_screen.dart';
import 'hours_screen.dart';
import 'sale_screens.dart';
import 'sales_screen.dart';
import 'site_orders_screen.dart';
import 'stock_screen.dart';
import 'vendor_home_screen.dart';

/// Espace vendeur : comptoir d'un dépôt ou d'un point relais.
class VendorShell extends StatefulWidget {
  const VendorShell({super.key});
  @override
  State<VendorShell> createState() => _VendorShellState();
}

class _VendorShellState extends State<VendorShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final pages = [
      VendorHomeScreen(
          onOpenStock: () => _go(3),
          onOpenSales: () => _go(2),
          onOpenOrders: () => _go(1),
          onOpenClients: () => _go(4)),
      const SiteOrdersScreen(),
      const SalesScreen(),
      const StockScreen(),
      const ClientsScreen(),
      ProfileScreen(extra: [
        const SizedBox(height: 12),
        BeCard(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const HoursScreen())),
          child: Row(children: [
            const IconBubble(Icons.schedule),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Horaires d\'ouverture', 'Opening hours'), style: const TextStyle(fontSize: 15)),
                Text(
                    '${AppScope.of(context).site.opens} – ${AppScope.of(context).site.closes} · ${AppScope.of(context).site.open ? tr('Ouvert', 'Open') : tr('Fermé', 'Closed')}',
                    style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: BE.faint),
          ]),
        ),
        const SizedBox(height: 10),
        BeCard(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const DaySummaryScreen())),
          child: Row(children: [
            const IconBubble(Icons.receipt_long_outlined),
            const SizedBox(width: 12),
            Expanded(child: Text(tr('Bilan du jour et clôture', 'Day summary and closing'), style: const TextStyle(fontSize: 15))),
            const Icon(Icons.chevron_right, color: BE.faint),
          ]),
        ),
      ]),
    ];
    return Scaffold(
      body: FadeIndexedStack(index: _index, children: pages),
      bottomNavigationBar: ScanNavBar(
        items: const [
          Icons.home_outlined,
          Icons.local_shipping_outlined,
          Icons.receipt_long_outlined,
          Icons.inventory_2_outlined,
          Icons.people_outline,
          Icons.person_outline,
        ],
        labels: [
          tr('Accueil', 'Home'),
          tr('Commandes', 'Orders'),
          tr('Ventes', 'Sales'),
          'Stock',
          tr('Clients', 'Clients'),
          tr('Compte', 'Account'),
        ],
        index: _index,
        onTap: _go,
        onScan: () => startSaleFlow(context),
      ),
    );
  }
}

/// Parcours de vente : scan de la bouteille → type et paiement → enregistrement.
Future<void> startSaleFlow(BuildContext context) async {
  final app = AppScope.read(context);
  final code = await ScannerScreen.open(
    context,
    title: tr('Scanner une vente', 'Scan a sale'),
    hint: tr('Scannez le QR de la collerette de la bouteille vendue', 'Scan the QR code on the collar of the bottle being sold'),
    validator: app.checkSaleBottle,
  );
  if (code == null || !context.mounted) return;
  final sale = await Navigator.of(context)
      .push<Sale>(MaterialPageRoute<Sale>(builder: (_) => SaleFormScreen(bottleCode: code)));
  if (sale == null || !context.mounted) return;
  final again = await Navigator.of(context)
      .push<bool>(MaterialPageRoute<bool>(builder: (_) => SaleRecordedScreen(sale: sale)));
  if (again == true && context.mounted) {
    await startSaleFlow(context);
  }
}

String saleSubtitle(Sale sale) => '${sale.type.label} · ${sale.payment.label} · ${hhmm(sale.scannedAt)}';
