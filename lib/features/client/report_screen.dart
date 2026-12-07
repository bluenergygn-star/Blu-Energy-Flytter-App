import '../../core/i18n.dart';
import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';

/// Signaler un problème : poids, collerette, bouteille, retard, livreur, fuite.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, this.order});
  final GasOrder? order;
  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  String? _type;
  final _text = TextEditingController();
  bool _photo = false;

  static const _types = [
    ('Poids incorrect', Icons.monitor_weight_outlined, false),
    ('Fuite ou odeur de gaz', Icons.warning_amber_rounded, true),
    ('Collerette rompue ou absente', Icons.shield_outlined, false),
    ('Bouteille abîmée', Icons.inventory_2_outlined, false),
    ('Retard important', Icons.schedule, false),
    ('Comportement du livreur', Icons.chat_bubble_outline, false),
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Signaler un problème', 'Report a problem'))),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        if (o != null)
          BeCard(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              const IconBubble(Icons.check, bg: BE.greenLight, fg: BE.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text('${o.ref} · ${o.format.label}', style: const TextStyle(fontWeight: FontWeight.w500)),
              ),
            ]),
          ),
        SectionTitle(tr('Quel est le problème ?', 'What is the problem?')),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.1,
          children: [
            for (final (label, icon, urgent) in _types)
              InkWell(
                onTap: () => setState(() => _type = label),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: urgent ? BE.redLight : (_type == label ? const Color(0xFFF3F7FE) : Colors.white),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _type == label ? (urgent ? BE.red : BE.blue) : BE.border,
                        width: _type == label ? 1.5 : 1),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(icon, size: 20, color: urgent ? BE.red : BE.blue),
                    const SizedBox(height: 4),
                    Text(trv(label), style: TextStyle(fontSize: 13, color: urgent ? BE.red : BE.text)),
                  ]),
                ),
              ),
          ],
        ),
        if (_type == 'Fuite ou odeur de gaz')
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: BE.red, borderRadius: BorderRadius.circular(14)),
            child: Text(
              tr('Urgence : fermez le robinet de la bouteille, ouvrez les fenêtres, n\'allumez ni flamme ni interrupteur. Un technicien est prévenu.', 'Emergency: close the bottle valve, open the windows, do not light a flame or touch switches. A technician has been alerted.'),
              style: const TextStyle(color: Colors.white),
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          maxLines: 3,
          decoration: InputDecoration(hintText: tr('Décrivez ce qui ne va pas', 'Describe what is wrong')),
        ),
        const SizedBox(height: 10),
        BeCard(
          onTap: () => setState(() => _photo = !_photo),
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(_photo ? Icons.check_circle : Icons.photo_camera_outlined, color: _photo ? BE.green : BE.blue),
            const SizedBox(width: 10),
            Expanded(
                child: Text(_photo ? tr('Photo ajoutée', 'Photo added') : tr('Ajoutez une photo de la bouteille ou de la collerette', 'Add a photo of the bottle or the seal collar'),
                    style: const TextStyle(color: BE.muted))),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _type == null
              ? null
              : () {
                  toast(context, tr('Signalement envoyé. Un conseiller vous répond rapidement.', 'Report sent. An adviser will reply shortly.'));
                  Navigator.pop(context);
                },
          child: Text(tr('Envoyer le signalement', 'Send the report')),
        ),
      ]),
    );
  }
}
