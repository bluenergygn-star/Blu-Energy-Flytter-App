import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'vendor_home_screen.dart';

/// Ventes du comptoir et état de leur synchronisation.
class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});
  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  int _filter = 0; // 0 aujourd'hui, 1 en attente, 2 tout

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = [...app.sales]..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    final list = switch (_filter) {
      0 => app.salesToday,
      1 => all.where((s) => s.sync == SyncStatus.pending).toList(),
      _ => all,
    };
    return Scaffold(
      appBar: AppBar(title: Text(tr('Mes ventes', 'My sales')), automaticallyImplyLeading: false),
      body: RefreshIndicator(
        onRefresh: app.flush,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
          _statusCard(app),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            ChoicePill(
                label: tr('Aujourd\'hui ${app.salesToday.length}', 'Today ${app.salesToday.length}'),
                selected: _filter == 0,
                onTap: () => setState(() => _filter = 0)),
            ChoicePill(
                label: tr('En attente ${app.pendingSales}', 'Pending ${app.pendingSales}'),
                selected: _filter == 1,
                onTap: () => setState(() => _filter = 1)),
            ChoicePill(label: tr('Tout', 'All'), selected: _filter == 2, onTap: () => setState(() => _filter = 2)),
          ]),
          const SizedBox(height: 12),
          if (list.isEmpty)
            BeCard(child: Text(tr('Aucune vente ici.', 'No sales here.'), style: const TextStyle(color: BE.muted)))
          else
            BeCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(children: [
                for (var i = 0; i < list.length; i++) ...[
                  if (i > 0) const Divider(height: 1, color: BE.border),
                  SaleTile(sale: list[i]),
                ],
              ]),
            ),
          const SizedBox(height: 12),
          Text(
            tr('Chaque vente garde l\'heure réelle du scan, même envoyée plus tard.', 'Each sale keeps the actual scan time, even if sent later.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: BE.muted, fontSize: 12.5),
          ),
        ]),
      ),
    );
  }

  Widget _statusCard(AppState app) {
    final offline = !app.online;
    return BeCard(
      color: BE.dark,
      borderColor: null,
      padding: const EdgeInsets.all(14),
      child: Row(children: [
        IconBubble(offline ? Icons.wifi_off : Icons.cloud_done_outlined,
            size: 42,
            bg: Colors.white.withAlpha(30),
            fg: offline ? const Color(0xFFFFB547) : const Color(0xFF8FD19E)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(offline ? tr('Hors ligne', 'Offline') : (app.pendingSales > 0 ? tr('Envoi en cours', 'Sending') : tr('Tout est envoyé', 'Everything is sent')),
                style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
            Text(
              app.pendingSales > 0
                  ? tr('${app.pendingSales} vente(s) gardée(s) sur le téléphone', '${app.pendingSales} sale(s) kept on the phone')
                  : (app.lastSync == null ? tr('Dashboard à jour', 'Dashboard up to date') : tr('Dernier envoi à ${hhmm(app.lastSync!)}', 'Last sent at ${hhmm(app.lastSync!)}')),
              style: const TextStyle(color: Color(0xFFAEB6C2), fontSize: 12.5),
            ),
          ]),
        ),
        IconButton(
          onPressed: app.online ? app.flush : null,
          icon: Icon(Icons.sync, color: app.online ? Colors.white : Colors.white24),
          tooltip: tr('Réessayer', 'Retry'),
        ),
      ]),
    );
  }
}
