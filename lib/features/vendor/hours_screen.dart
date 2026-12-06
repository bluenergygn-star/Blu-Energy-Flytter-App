import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Pastille « Ouvert · ferme à 20h » / « Fermé · ouvre à 7h » du point de vente.
String openLabel(Depot d) => d.forceClosed
    ? 'Fermé par blue energy'
    : d.open
        ? 'Ouvert · ferme à ${d.closes}'
        : 'Fermé · ouvre à ${d.opens}';

/// Heures d'ouverture et de fermeture du point de vente. Le statut Ouvert / Fermé n'est pas
/// réglé à la main : il suit ces heures, pour le vendeur comme pour les clients.
class HoursScreen extends StatefulWidget {
  const HoursScreen({super.key});
  @override
  State<HoursScreen> createState() => _HoursScreenState();
}

class _HoursScreenState extends State<HoursScreen> {
  late int _opens;
  late int _closes;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final d = AppScope.read(context).site;
    _opens = d.opensMin;
    _closes = d.closesMin;
  }

  TimeOfDay _tod(int m) => TimeOfDay(hour: m ~/ 60, minute: m % 60);

  Future<void> _pick(bool opening) async {
    final t = await showTimePicker(
      context: context,
      initialTime: _tod(opening ? _opens : _closes),
      helpText: opening ? 'Heure d\'ouverture' : 'Heure de fermeture',
      builder: (ctx, child) => MediaQuery(
          data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t == null) return;
    setState(() => opening ? _opens = t.hour * 60 + t.minute : _closes = t.hour * 60 + t.minute);
  }

  Future<void> _save() async {
    final app = AppScope.read(context);
    setState(() => _saving = true);
    final ok = await app.setSiteHours(_opens, _closes);
    if (!mounted) return;
    setState(() => _saving = false);
    if (!ok) {
      toast(context, 'L\'ouverture et la fermeture ne peuvent pas être à la même heure', error: true);
      return;
    }
    toast(context, 'Horaires enregistrés · ${app.site.open ? 'votre point est ouvert' : 'votre point est fermé'} maintenant');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final preview = app.site.copyWith(opensMin: _opens, closesMin: _closes);
    final changed = _opens != app.site.opensMin || _closes != app.site.closesMin;
    final overnight = _closes <= _opens;
    return Scaffold(
      appBar: AppBar(title: const Text('Horaires d\'ouverture')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        BeCard(
          child: Row(children: [
            IconBubble(preview.open ? Icons.storefront_outlined : Icons.lock_clock_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(app.site.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                const SizedBox(height: 4),
                StatusChip(openLabel(preview),
                    tone: preview.open ? ChipTone.green : ChipTone.red),
              ]),
            ),
          ]),
        ),
        const SectionTitle('Mes heures'),
        BeCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(children: [
            _TimeRow(
                icon: Icons.wb_sunny_outlined,
                label: 'Ouverture',
                value: Depot.hourLabel(_opens),
                onTap: () => _pick(true)),
            const Divider(height: 1),
            _TimeRow(
                icon: Icons.nights_stay_outlined,
                label: 'Fermeture',
                value: Depot.hourLabel(_closes),
                onTap: () => _pick(false)),
          ]),
        ),
        const SizedBox(height: 10),
        Text(
            overnight
                ? 'Fermeture après minuit : le point reste ouvert jusqu\'à ${Depot.hourLabel(_closes)} le lendemain.'
                : 'Votre point s\'ouvre tout seul à ${Depot.hourLabel(_opens)} et se ferme à ${Depot.hourLabel(_closes)}, chaque jour. Il n\'y a rien d\'autre à régler : le statut « Ouvert » ou « Fermé » est celui que voient les clients.',
            style: const TextStyle(color: BE.muted, fontSize: 13)),
        if (app.site.forceClosed) ...[
          const SizedBox(height: 10),
          const BeCard(
            color: BE.orangeLight,
            borderColor: Color(0xFFFBE3B8),
            child: Text(
                'blue energy a fermé ce point de vente exceptionnellement. Il restera fermé malgré vos heures jusqu\'à sa réouverture.',
                style: TextStyle(color: Color(0xFF8A5300), fontSize: 13)),
          ),
        ],
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving || !changed ? null : _save,
          child: const Text('Enregistrer les horaires'),
        ),
      ]),
    );
  }
}

class _TimeRow extends StatelessWidget {
  const _TimeRow({required this.icon, required this.label, required this.value, required this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(children: [
            Icon(icon, color: BE.blue, size: 22),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: BE.blue)),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: BE.faint),
          ]),
        ),
      );
}
