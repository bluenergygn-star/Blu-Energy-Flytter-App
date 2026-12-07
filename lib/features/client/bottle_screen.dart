import '../../core/design.dart';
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
                    StatusChip(tr('Requalifiée', 'Requalified'), tone: ChipTone.green),
                    const SizedBox(height: 6),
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
                  child: _figure(tr('Dernier poids', 'Last weight'), kg(b.lastWeight),
                      tr('pesée le ${b.lastWeightDate}', 'weighed on ${trv(b.lastWeightDate)}')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _figure(tr('Requalification', 'Requalification'), b.requalified,
                      tr('prochaine ${b.nextRequalification}', 'next ${b.nextRequalification}')),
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
        style: FilledButton.styleFrom(backgroundColor: BE.redLight, foregroundColor: BE.red),
        onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReportScreen())),
        icon: const Icon(Icons.warning_amber_rounded),
        label: Text(tr('Urgence fuite de gaz', 'Gas leak emergency')),
      ),
    ]);
  }
  Widget _figure(String label, String value, String note) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white60, fontSize: 12)),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        Text(note, style: const TextStyle(color: Colors.white60, fontSize: 11.5)),
      ]);
}
