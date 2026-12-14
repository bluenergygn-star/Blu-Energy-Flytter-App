import 'dart:convert';

import '../../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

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
  /// Photo en base64, réduite pour passer sur un réseau lent.
  String? _photo;

  Future<void> _pickPhoto() async {
    if (_photo != null) {
      setState(() => _photo = null);
      return;
    }
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.photo_camera_outlined),
            title: Text(tr('Prendre une photo', 'Take a photo')),
            onTap: () => Navigator.pop(sheet, ImageSource.camera),
          ),
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 24), leading: const Icon(Icons.photo_library_outlined),
            title: Text(tr('Choisir dans la galerie', 'Choose from gallery')),
            onTap: () => Navigator.pop(sheet, ImageSource.gallery),
          ),
        ]),
      ),
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
      if (file == null) return;
      final data = base64Encode(await file.readAsBytes());
      if (mounted) setState(() => _photo = data);
    } catch (_) {
      if (mounted) toast(context, tr('Impossible d\'ajouter la photo', 'Could not add the photo'), error: true);
    }
  }

  static const _types = [
    ('poids', 'Poids incorrect', Icons.monitor_weight_outlined, false),
    ('fuite', 'Fuite ou odeur de gaz', Icons.warning_amber_rounded, true),
    ('collerette', 'Collerette rompue ou absente', Icons.shield_outlined, false),
    ('bouteille', 'Bouteille abîmée', Icons.inventory_2_outlined, false),
    ('retard', 'Retard important', Icons.schedule, false),
    ('livreur', 'Comportement du livreur', Icons.chat_bubble_outline, false),
  ];

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final app = AppScope.of(context);
    final leak = _type == 'fuite';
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
            for (final (code, label, icon, urgent) in _types)
              InkWell(
                onTap: () => setState(() => _type = code),
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: urgent ? BE.redLight : (_type == code ? const Color(0xFFF3F7FE) : Colors.white),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                        color: _type == code ? (urgent ? BE.red : BE.blue) : BE.border,
                        width: _type == code ? 1.5 : 1),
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
        if (leak)
          Container(
            margin: const EdgeInsets.only(top: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: BE.red, borderRadius: BorderRadius.circular(14)),
            child: Text(
              '${tr('Urgence : fermez le robinet de la bouteille, ouvrez les fenêtres, n\'allumez ni flamme ni interrupteur.', 'Emergency: close the bottle valve, open the windows, do not light a flame or touch switches.')} '
              '${app.online ? tr('Envoyez ce signalement : il part en urgence.', 'Send this report: it goes out as an emergency.') : tr('Pas de réseau : le signalement ne peut pas partir. Appelez-nous sans attendre.', 'No network: the report cannot be sent yet. Call us right away.')}',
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
          onTap: _pickPhoto,
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Icon(_photo != null ? Icons.check_circle : Icons.photo_camera_outlined,
                color: _photo != null ? BE.green : BE.blue),
            const SizedBox(width: 10),
            Expanded(
                child: Text(
                    _photo != null
                        ? tr('Photo ajoutée · toucher pour retirer', 'Photo added · tap to remove')
                        : tr('Ajoutez une photo de la bouteille ou de la collerette', 'Add a photo of the bottle or the seal collar'),
                    style: const TextStyle(color: BE.muted))),
          ]),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _type == null
              ? null
              : () {
                  final label = _types.firstWhere((t) => t.$1 == _type).$2;
                  final details = _text.text.trim();
                  app.reportProblem(
                      type: _type!, description: details.isEmpty ? label : '$label : $details', order: o, photo: _photo);
                  toast(
                      context,
                      app.online
                          ? tr('Envoi du signalement. Vous serez prévenu à sa réception.', 'Sending your report. You will be told when it arrives.')
                          : tr('Pas de réseau : signalement gardé sur le téléphone, envoyé au retour du réseau.', 'No network: report kept on the phone, sent when the network is back.'));
                  Navigator.pop(context);
                },
          child: Text(tr('Envoyer le signalement', 'Send the report')),
        ),
      ]),
    );
  }
}
