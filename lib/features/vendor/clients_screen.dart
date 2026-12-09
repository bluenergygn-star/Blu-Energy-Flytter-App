import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'site_orders_screen.dart';
import 'vendor_home_screen.dart';

/// Clients du site : ceux qui ont commandé ou acheté au comptoir avec leur numéro.
class ClientsScreen extends StatefulWidget {
  const ClientsScreen({super.key});
  @override
  State<ClientsScreen> createState() => _ClientsScreenState();
}

class _ClientsScreenState extends State<ClientsScreen> {
  final _search = TextEditingController();
  int _filter = 0; // 0 tous, 1 commande en cours

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = app.siteClients;
    final q = _search.text.trim().toLowerCase();
    final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
    final list = all.where((c) {
      if (_filter == 1 && c.openOrders == 0) return false;
      if (q.isEmpty) return true;
      return c.name.toLowerCase().contains(q) || (digits.isNotEmpty && c.phone.contains(digits));
    }).toList();
    final withOrder = all.where((c) => c.openOrders > 0).length;

    return Scaffold(
      appBar: AppBar(title: Text(tr('Mes clients', 'My customers')), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: app.refreshSiteOrders,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const OfflineBanner(),
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: tr('Chercher un nom ou un numéro', 'Search a name or number'),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: q.isEmpty
                    ? null
                    : IconButton(
                        tooltip: tr('Effacer', 'Clear'),
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              ChoicePill(
                  label: tr('Tous ${all.length}', 'All ${all.length}'),
                  selected: _filter == 0,
                  onTap: () => setState(() => _filter = 0)),
              ChoicePill(
                  label: tr('Commande en cours $withOrder', 'Open order $withOrder'),
                  selected: _filter == 1,
                  onTap: () => setState(() => _filter = 1)),
            ]),
            const SizedBox(height: 12),
            if (list.isEmpty)
              BeCard(
                  child: Text(
                      all.isEmpty
                          ? tr('Pas encore de client. Ils apparaissent ici dès qu\'ils commandent, ou quand vous saisissez leur numéro à la vente.', 'No customers yet. They appear here once they order, or when you enter their number at a sale.')
                          : tr('Aucun client ne correspond.', 'No matching customer.'),
                      style: const TextStyle(color: BE.muted)))
            else
              for (final c in list)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ClientTile(client: c),
                ),
          ],
        ),
      ),
    );
  }
}

class _ClientTile extends StatelessWidget {
  const _ClientTile({required this.client});
  final SiteClient client;

  @override
  Widget build(BuildContext context) {
    final c = client;
    final last = c.lastActivity;
    return BeCard(
      onTap: () => Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => ClientDetailScreen(phone: c.phone))),
      padding: const EdgeInsets.all(12),
      child: Row(children: [
        Avatar(c.name, size: 44),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w500)),
            Text('+224 ${c.phone}', style: const TextStyle(color: BE.muted, fontSize: 12.5)),
            Text(
              c.purchases == 0
                  ? tr('Aucun achat${last == null ? '' : ' · ${whenLabel(last)}'}', 'No purchase yet${last == null ? '' : ' · ${whenLabel(last)}'}')
                  : tr('${c.purchases} achat${c.purchases > 1 ? 's' : ''} · ${gnf(c.spent)} GNF${last == null ? '' : ' · ${whenLabel(last)}'}', '${c.purchases} purchase${c.purchases > 1 ? 's' : ''} · ${gnf(c.spent)} GNF${last == null ? '' : ' · ${whenLabel(last)}'}'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: BE.faint, fontSize: 12),
            ),
          ]),
        ),
        if (c.openOrders > 0) ...[
          const SizedBox(width: 6),
          StatusChip(tr('${c.openOrders} en cours', '${c.openOrders} in progress'), tone: ChipTone.orange),
        ],
      ]),
    );
  }
}

/// Fiche d'un client : coordonnées, totaux, commandes et achats au comptoir.
class ClientDetailScreen extends StatelessWidget {
  const ClientDetailScreen({super.key, required this.phone});

  /// Numéro sans indicatif (clé du client).
  final String phone;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final key = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final matches = app.siteClients.where((c) => c.phone == key);
    if (matches.isEmpty) {
      return Scaffold(
          appBar: AppBar(title: Text(tr('Client', 'Customer'))),
          body: Center(child: Text(tr('Aucune activité pour ce numéro.', 'No activity for this number.'))));
    }
    final c = matches.first;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Fiche client', 'Customer details'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        BeCard(
          child: Row(children: [
            Avatar(c.name, size: 56),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
                Text('+224 ${c.phone}', style: const TextStyle(color: BE.muted)),
              ]),
            ),
            IconButton(
              tooltip: tr('Copier le numéro', 'Copy number'),
              onPressed: () => copyClientPhone(context, c.phone),
              icon: const Icon(Icons.copy_outlined, size: 20, color: BE.blue),
            ),
          ]),
        ),
        const SizedBox(height: 10),
        Row(children: [
          _stat('${c.purchases}', 'achats'),
          const SizedBox(width: 10),
          _stat(gnfShort(c.spent), tr('GNF dépensés', 'GNF spent')),
          const SizedBox(width: 10),
          _stat('${c.openOrders}', tr('en cours', 'in progress')),
        ]),
        if (c.orders.isNotEmpty) ...[
          SectionTitle(tr('Commandes', 'Orders')),
          for (final o in c.orders)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: SiteOrderTile(order: o)),
        ],
        if (c.sales.isNotEmpty) ...[
          SectionTitle(tr('Achats au comptoir', 'Counter purchases')),
          BeCard(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(children: [
              for (var i = 0; i < c.sales.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: BE.border),
                SaleTile(sale: c.sales[i]),
              ],
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _stat(String v, String l) => Expanded(
        child: BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
            Text(l, style: const TextStyle(color: BE.muted, fontSize: 12)),
          ]),
        ),
      );
}
