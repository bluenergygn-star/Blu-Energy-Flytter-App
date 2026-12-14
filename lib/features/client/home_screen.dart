import '../../core/animations.dart';
import '../../core/design.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
  const HomeScreen(
      {super.key, required this.onDepots, required this.onTracking});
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
    final s = app.session;
    if (s == null) return const SizedBox.shrink();
    final active = app.activeOrder;
    final depots = [...app.depots]
      ..sort(Depot.byDistance);
    final every = app.refillEveryDays, last = app.lastRefill;
    final level = every == null || last == null
        ? null
        : (1 - DateTime.now().difference(last.createdAt).inDays / every)
            .clamp(0.0, 1.0)
            .toDouble();
    return AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: ListView(padding: EdgeInsets.zero, children: [
          Backdrop(
            radius: const BorderRadius.vertical(bottom: Radius.circular(34)),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  18, MediaQuery.of(context).padding.top + 10, 18, 22),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Avatar(s.name, size: 42, bg: Colors.white, fg: BE.blue),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('Bonjour,', 'Hello,'),
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 12)),
                              Text(s.name.split(' ').first,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800)),
                            ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                            color: Colors.white.withAlpha(30),
                            borderRadius: BorderRadius.circular(30)),
                        child: const Row(children: [
                          Icon(Icons.place_outlined,
                              color: Colors.white, size: 15),
                          SizedBox(width: 4),
                          Text('Kipé',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700)),
                        ]),
                      ),
                      const SizedBox(width: 6),
                      const NotificationBell(dark: true),
                    ]),
                    const SizedBox(height: 22),
                    Row(children: [
                      Expanded(
                        child: Rise(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Eyebrow(
                                    tr('Gaz domestique · Conakry',
                                        'Home gas · Conakry'),
                                    color: const Color(0xFF9DB6E3)),
                                const SizedBox(height: 8),
                                Text.rich(
                                  TextSpan(children: [
                                    TextSpan(
                                        text:
                                            tr('Votre gaz,\n', 'Your gas,\n')),
                                    TextSpan(
                                        text: tr('livré et pesé.',
                                            'delivered and weighed.'),
                                        style: serif(33,
                                            color: const Color(0xFFBBD2FF))),
                                  ]),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 30,
                                      fontWeight: FontWeight.w800,
                                      height: 1.15),
                                ),
                              ]),
                        ),
                      ),
                      Floating(
                          child: GasBottle(
                              height: 130,
                              label: tr('12,5 kg', '12.5 kg'),
                              tilt: .09)),
                    ]),
                    const SizedBox(height: 14),
                    Wrap(spacing: 14, runSpacing: 6, children: [
                      _Feature(Icons.monitor_weight_outlined,
                          tr('Pesé devant vous', 'Weighed in front of you')),
                      _Feature(Icons.shield_outlined,
                          tr('Contrôle offert', 'Free safety check')),
                      _Feature(Icons.schedule, tr('7j/7', '7 days a week')),
                    ]),
                    const SizedBox(height: 18),
                    GestureDetector(
                      onTap: onDepots,
                      child: Container(
                        height: 50,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: Colors.white.withAlpha(30),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: Colors.white.withAlpha(50)),
                        ),
                        child: Row(children: [
                          const Icon(Icons.search, color: Colors.white70),
                          const SizedBox(width: 8),
                          Text(tr('Rechercher un dépôt', 'Find a depot'),
                              style: const TextStyle(color: Colors.white70)),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(22),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(22),
                        onTap: () => _order(context),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Row(children: [
                            const IconBubble(
                                Icons.local_fire_department_outlined,
                                size: 46,
                                bg: BE.orangeLight,
                                fg: BE.orange),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(tr('Commander du gaz', 'Order gas'),
                                  style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800)),
                            ),
                            const IconBubble(Icons.arrow_forward,
                                size: 46, bg: BE.blue, fg: Colors.white),
                          ]),
                        ),
                      ),
                    ),
                  ]),
            ),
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
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              tr('Commande ${active.ref} · ${active.status.label}',
                                  'Order ${active.ref} · ${active.status.label}'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500)),
                          Text(
                              active.sync == SyncStatus.pending
                                  ? tr(
                                      'Préparée sur le téléphone, envoyée à la reconnexion',
                                      'Prepared on the phone, sent on reconnection')
                                  : '${active.format.label} · ${trv(active.slot)}',
                              style: const TextStyle(
                                  color: BE.muted, fontSize: 12.5)),
                        ]),
                  ),
                  const Icon(Icons.chevron_right, color: BE.faint),
                ]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: BeCard(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const IconBubble(Icons.autorenew),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr('Recharger mon gaz', 'Refill my gas'),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15)),
                              Text(
                                  app.lastRefill == null
                                      ? tr(
                                          'Votre bouteille est vide ? Demandez une recharge.',
                                          'Is your bottle empty? Request a refill.')
                                      : tr(
                                          'Dernière recharge le ${dayMonth(app.lastRefill!.createdAt)} · ${app.lastRefill!.format.label}',
                                          'Last refill on ${dayMonth(app.lastRefill!.createdAt)} · ${app.lastRefill!.format.label}'),
                                  style: const TextStyle(
                                      color: BE.muted, fontSize: 12.5)),
                            ]),
                      ),
                    ]),
                    if (level != null) ...[
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                            child: Text(tr('Niveau estimé', 'Estimated level'),
                                style: const TextStyle(
                                    color: BE.muted, fontSize: 12))),
                        Text('${(level * 100).round()} %',
                            style: TextStyle(
                                color: level < .4 ? BE.orange : BE.green,
                                fontWeight: FontWeight.w800,
                                fontSize: 12)),
                      ]),
                      const SizedBox(height: 6),
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: level),
                        duration: motion(context, 900),
                        curve: Curves.easeOutCubic,
                        builder: (_, v, __) => ThinBar(v,
                            color: level < .4 ? BE.orange : BE.green,
                            height: 8),
                      ),
                    ],
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: BE.ink,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10)),
                          onPressed:
                              active != null ? null : () => askRefill(context),
                          child: Text(active != null
                              ? tr('Recharge en cours', 'Refill in progress')
                              : tr(
                                  'Demander une recharge', 'Request a refill')),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 50)),
                        onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                                builder: (_) =>
                                    RefillsScreen(onTracking: onTracking))),
                        child: Text(tr('Historique', 'History')),
                      ),
                    ]),
                  ]),
            ),
          ),
          if (depots.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SectionTitle(tr('Près de vous', 'Near you'),
                action: tr('Voir tout', 'See all'), onAction: onDepots),
          ),
          if (depots.isNotEmpty) SizedBox(
            height: 172,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: depots.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, i) => DepotCard(depot: depots[i]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Backdrop(
              dark: true,
              radius: BorderRadius.circular(26),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(children: [
                  Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Eyebrow(
                              tr('Prix homologué partout',
                                  'Regulated price everywhere'),
                              color: const Color(0xFF9DB6E3)),
                          const SizedBox(height: 8),
                          Text(tr('Bouteille 12,5 kg', '12.5 kg bottle'),
                              style: const TextStyle(color: Colors.white70)),
                          Text(gnf(BottleFormat.kg12.price, withUnit: true),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 26,
                                  fontWeight: FontWeight.w800)),
                        ]),
                  ),
                  GasBottle(
                      height: 92, label: tr('12,5 kg', '12.5 kg'), tilt: .12),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SectionTitle(tr('Pourquoi blue energy', 'Why blue energy')),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: IntrinsicHeight(
              child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, w) in [
                      (
                        Icons.monitor_weight_outlined,
                        tr('Pesé devant vous', 'Weighed in front of you')
                      ),
                      (
                        Icons.shield_outlined,
                        tr('Contrôle offert', 'Free safety check')
                      ),
                      (
                        Icons.schedule,
                        tr('7j/7 tous les jours', 'Open every day')
                      ),
                    ].indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: BeCard(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                IconBubble(w.$1, size: 36),
                                const SizedBox(height: 10),
                                Text(w.$2,
                                    style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700)),
                              ]),
                        ),
                      ),
                    ],
                  ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: BE.orangeLight,
                  borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: BE.orange),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Eyebrow(tr('Conseil sécurité', 'Safety tip'),
                            color: BE.orange),
                        const SizedBox(height: 4),
                        Text(
                            tr('Fermez le robinet après chaque usage, même pour une courte pause.',
                                'Close the valve after each use, even for a short break.'),
                            style: const TextStyle(fontSize: 12.5)),
                      ]),
                ),
              ]),
            ),
          ),
        ]));
  }
}

class _Feature extends StatelessWidget {
  const _Feature(this.icon, this.label);
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: Colors.white),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 13)),
      ]);
}
