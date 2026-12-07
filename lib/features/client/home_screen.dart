import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/notifications_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import 'depots_screen.dart';
import 'order_screen.dart';
import 'refills_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onDepots, required this.onTracking});
  final VoidCallback onDepots;
  final VoidCallback onTracking;

  Future<void> _order(BuildContext context) async {
    final o = await Navigator.of(context).push<GasOrder>(
        MaterialPageRoute<GasOrder>(builder: (_) => const OrderScreen()));
    if (o != null) onTracking();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.session!;
    final active = app.activeOrder;
    final depots = [...app.depots]..sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return ListView(padding: EdgeInsets.zero, children: [
      Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF0B3F9E), BE.blue]),
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        ),
        padding: EdgeInsets.fromLTRB(18, MediaQuery.of(context).padding.top + 10, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(s.name, size: 40, bg: Colors.white, fg: BE.blue),
            const Expanded(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(Icons.place_outlined, color: Colors.white, size: 16),
                SizedBox(width: 4),
                Text('Kipé, Conakry', style: TextStyle(color: Colors.white)),
              ]),
            ),
            const NotificationBell(dark: true),
          ]),
          const SizedBox(height: 22),
          const Row(children: [
            BlueSymbol(size: 16, bg: Colors.white, fg: BE.blue),
            SizedBox(width: 6),
            Text('blue energy', style: TextStyle(color: Color(0xFFC7D6F3), fontSize: 13)),
          ]),
          const SizedBox(height: 6),
          Text(tr('Votre gaz,\nlivré et pesé', 'Your gas,\ndelivered and weighed'),
              style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w500, height: 1.1)),
          const SizedBox(height: 12),
          Wrap(spacing: 14, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            _Feature(Icons.monitor_weight_outlined, tr('Pesé devant vous', 'Weighed in front of you')),
            _Feature(Icons.shield_outlined, tr('Contrôle offert', 'Free safety check')),
            const _Feature(Icons.schedule, '7j/7'),
          ]),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: onDepots,
            child: Container(
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(30),
                borderRadius: BorderRadius.circular(30),
                border: Border.all(color: Colors.white.withAlpha(50)),
              ),
              child: Row(children: [
                const Icon(Icons.search, color: Colors.white70),
                const SizedBox(width: 8),
                Text(tr('Rechercher un dépôt', 'Find a depot'), style: const TextStyle(color: Colors.white70)),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0A46AE),
                  side: BorderSide(color: Colors.white.withAlpha(60))),
              onPressed: () => _order(context),
              child: Text(tr('Commander du gaz', 'Order gas')),
            ),
          ),
        ]),
      ),
      const OfflineBanner(),
      if (active != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: BeCard(
            onTap: onTracking,
            child: Row(children: [
              const IconBubble(Icons.local_shipping_outlined),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Commande ${active.ref} · ${active.status.label}', 'Order ${active.ref} · ${active.status.label}'),
                      style: const TextStyle(fontWeight: FontWeight.w500)),
                  Text(
                      active.sync == SyncStatus.pending
                          ? tr('Préparée sur le téléphone, envoyée à la reconnexion', 'Prepared on the phone, sent on reconnection')
                          : '${active.format.label} · ${trv(active.slot)}',
                      style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                ]),
              ),
              const Icon(Icons.chevron_right, color: BE.faint),
            ]),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        child: BeCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const IconBubble(Icons.autorenew),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('Recharger mon gaz', 'Refill my gas'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
                  Text(
                      app.lastRefill == null
                          ? tr('Votre bouteille est vide ? Demandez une recharge.', 'Is your bottle empty? Request a refill.')
                          : tr('Dernière recharge le ${dayMonth(app.lastRefill!.createdAt)} · ${app.lastRefill!.format.label}', 'Last refill on ${dayMonth(app.lastRefill!.createdAt)} · ${app.lastRefill!.format.label}'),
                      style: const TextStyle(color: BE.muted, fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: FilledButton(
                  onPressed: active != null ? null : () => askRefill(context),
                  child: Text(active != null ? tr('Recharge en cours', 'Refill in progress') : tr('Demander une recharge', 'Request a refill')),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => RefillsScreen(onTracking: onTracking))),
                child: Text(tr('Historique', 'History')),
              ),
            ]),
          ]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SectionTitle(tr('Dépôts blue energy près de vous', 'blue energy depots near you'), action: tr('Voir tout', 'See all'), onAction: onDepots),
      ),
      SizedBox(
        height: 190,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          scrollDirection: Axis.horizontal,
          itemCount: depots.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (context, i) => DepotCard(depot: depots[i]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: BE.blueLight, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            const Icon(Icons.verified_outlined, color: BE.blue),
            const SizedBox(width: 10),
            Expanded(
              child: Text(tr('Prix homologué partout · 12,5 kg : ${gnf(BottleFormat.kg12.price, withUnit: true)}', 'Regulated price everywhere · 12.5 kg: ${gnf(BottleFormat.kg12.price, withUnit: true)}'),
                  style: const TextStyle(color: BE.blue)),
            ),
          ]),
        ),
      ),
    ]);
  }
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: Colors.white),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ]);
}
