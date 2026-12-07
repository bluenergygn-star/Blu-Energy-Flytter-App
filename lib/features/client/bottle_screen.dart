import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../common/profile_screen.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/mock_data.dart';
import 'refills_screen.dart';
import 'report_screen.dart';

/// Ma bouteille (QR, requalification, dernier poids) + compte et sécurité.
class BottleScreen extends StatelessWidget {
  const BottleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const b = MockData.myBottle;
    return ProfileScreen(extra: [
      SectionTitle(tr('Ma bouteille', 'My bottle')),
      BeCard(
        child: Row(children: [
          Container(
            width: 74,
            height: 74,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(border: Border.all(color: BE.border), borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.qr_code_2, size: 64),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Numéro de série', 'Serial number'), style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(b.serial, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
              const SizedBox(height: 6),
              StatusChip(tr('Requalifiée', 'Requalified'), tone: ChipTone.green),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: BeCard(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Dernier poids constaté', 'Last measured weight'), style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(kg(b.lastWeight), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
              Text(tr('pesée le ${b.lastWeightDate}', 'weighed on ${trv(b.lastWeightDate)}'), style: const TextStyle(color: BE.muted, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: BeCard(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('Requalification', 'Requalification'), style: const TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(b.requalified, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
              Text(tr('prochaine ${b.nextRequalification}', 'next ${b.nextRequalification}'), style: const TextStyle(color: BE.muted, fontSize: 12)),
            ]),
          ),
        ),
      ]),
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
          for (final h in b.history) KeyValue(trv(h.split('|').first), trv(h.split('|').last)),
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
        style: FilledButton.styleFrom(backgroundColor: BE.red),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReportScreen())),
        icon: const Icon(Icons.warning_amber_rounded),
        label: Text(tr('Urgence fuite de gaz', 'Gas leak emergency')),
      ),
    ]);
  }
}
