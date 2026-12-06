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
      const SectionTitle('Ma bouteille'),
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
              const Text('Numéro de série', style: TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(b.serial, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w500)),
              const SizedBox(height: 6),
              const StatusChip('Requalifiée', tone: ChipTone.green),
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
              const Text('Dernier poids constaté', style: TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(kg(b.lastWeight), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
              Text('pesée le ${b.lastWeightDate}', style: const TextStyle(color: BE.muted, fontSize: 12)),
            ]),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: BeCard(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Requalification', style: TextStyle(color: BE.muted, fontSize: 12.5)),
              Text(b.requalified, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w500)),
              Text('prochaine ${b.nextRequalification}', style: const TextStyle(color: BE.muted, fontSize: 12)),
            ]),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      BeCard(
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RefillsScreen())),
        child: const Row(children: [
          IconBubble(Icons.autorenew),
          SizedBox(width: 12),
          Expanded(child: Text('Mes recharges · demander et historique', style: TextStyle(fontSize: 15))),
          Icon(Icons.chevron_right, color: BE.faint),
        ]),
      ),
      const SizedBox(height: 10),
      BeCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text('Historique', style: TextStyle(color: BE.muted)),
          ),
          for (final h in b.history) KeyValue(h.split('|').first, h.split('|').last),
        ]),
      ),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (_) => const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 28),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Bonnes pratiques', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              SizedBox(height: 10),
              Text('• Bouteille debout, à l\'air libre, jamais dans un placard fermé.'),
              Text('• Fermez le robinet après chaque utilisation.'),
              Text('• Vérifiez le tuyau : il se change tous les 5 ans ou s\'il est craquelé.'),
              Text('• Odeur de gaz : pas de flamme ni d\'interrupteur, ouvrez les fenêtres, appelez-nous.'),
            ]),
          ),
        ),
        child: const Text('Fiche de bonnes pratiques'),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        style: FilledButton.styleFrom(backgroundColor: BE.red),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReportScreen())),
        icon: const Icon(Icons.warning_amber_rounded),
        label: const Text('Urgence fuite de gaz'),
      ),
    ]);
  }
}
