import '../../core/design.dart';
import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/profile_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../state/app_state.dart';
import 'refills_screen.dart';
import 'report_screen.dart';

/// Ma bouteille (QR, requalification, dernier poids) + compte et sécurité.
class BottleScreen extends StatelessWidget {
  const BottleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final b = app.myBottle;
    // Démonstration : historique d'exemple. Sinon : mes recharges livrées.
    final history = app.api.isDemo
        ? b?.history ?? const <String>[]
        : [
            for (final o in app.refillsDone.take(5))
              '${o.type.what(o.format)}${o.weighed == null ? '' : ' · ${kg(o.weighed!)}'}|${o.createdAt.day.toString().padLeft(2, '0')}/${o.createdAt.month.toString().padLeft(2, '0')}/${o.createdAt.year}',
          ];
    final requalificationDue = b != null && _past(b.nextRequalification);
    return ProfileScreen(extra: [
      SectionTitle(tr('Ma bouteille', 'My bottle')),
      if (b == null)
        BeCard(
          child: Text(
              tr('Aucune bouteille rattachée à votre compte pour le moment. Elle apparaîtra après votre première livraison.',
                  'No bottle is linked to your account yet. It will appear after your first delivery.'),
              style: const TextStyle(color: BE.muted)),
        )
      else
      Rise(
        child: Backdrop(
          dark: true,
          radius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.qr_code_2, size: 64, color: BE.ink),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (b.requalified.isNotEmpty) ...[
                      StatusChip(
                          requalificationDue
                              ? tr('À requalifier', 'Requalification due')
                              : tr('Requalifiée', 'Requalified'),
                          tone: requalificationDue ? ChipTone.orange : ChipTone.green),
                      const SizedBox(height: 6),
                    ],
                    Text(b.serial,
                        style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(tr('Collerette QR vérifiée', 'QR collar verified'),
                        style: serif(16, color: const Color(0xFFBBD2FF))),
                  ]),
                ),
              ]),
              const Divider(height: 28, color: Colors.white24),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: _figure(
                      tr('Dernier poids', 'Last weight'),
                      b.lastWeight == null ? '—' : kg(b.lastWeight!),
                      b.lastWeightDate.isEmpty
                          ? ''
                          : tr('pesée le ${b.lastWeightDate}', 'weighed on ${trv(b.lastWeightDate)}')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _figure(
                      tr('Requalification', 'Requalification'),
                      b.requalified.isEmpty ? '—' : b.requalified,
                      b.nextRequalification.isEmpty
                          ? ''
                          : tr('prochaine ${b.nextRequalification}', 'next ${b.nextRequalification}')),
                ),
              ]),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 10),
      BeCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RefillsScreen())),
        child: Row(children: [
          const IconBubble(Icons.autorenew),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('Mes recharges · demander et historique', 'My refills · request and history'), style: const TextStyle(fontSize: 15))),
          const Icon(Icons.chevron_right, color: BE.faint),
        ]),
      ),
      const SizedBox(height: 10),
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('Historique', 'History'), style: const TextStyle(color: BE.muted)),
          ),
          if (history.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(tr('Aucune recharge pour le moment', 'No refill yet'), style: const TextStyle(color: BE.muted)),
            ),
          for (final h in history) KeyValue(trv(h.split('|').first), trv(h.split('|').last)),
        ]),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Bonnes pratiques', 'Good practices'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              Text(tr('• Bouteille debout, à l\'air libre, jamais dans un placard fermé.', '• Keep the bottle upright, in open air, never in a closed cupboard.')),
              Text(tr('• Fermez le robinet après chaque utilisation.', '• Close the valve after each use.')),
              Text(tr('• Vérifiez le tuyau : il se change tous les 5 ans ou s\'il est craquelé.', '• Check the hose: replace it every 5 years or if it is cracked.')),
              Text(tr('• Odeur de gaz : pas de flamme ni d\'interrupteur, ouvrez les fenêtres, appelez-nous.', '• Smell of gas: no flame, no switches, open the windows, call us.')),
            ]),
          ),
        ),
        child: Text(tr('Fiche de bonnes pratiques', 'Good practices sheet')),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: BE.redLight, foregroundColor: BE.red),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReportScreen())),
        icon: const Icon(Icons.warning_amber_rounded),
        label: Text(tr('Urgence fuite de gaz', 'Gas leak emergency')),
      ),
    ]);
  }
  /// [month] au format « MM/AAAA ».
  static bool _past(String month) {
    final p = month.split('/');
    if (p.length != 2) return false;
    final m = int.tryParse(p[0]), y = int.tryParse(p[1]);
    return m != null && y != null && DateTime(y, m + 1).isBefore(DateTime.now());
  }

  Widget _figure(String label, String value, String note) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        Text(note, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
      ]);
}
