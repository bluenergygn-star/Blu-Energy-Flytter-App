import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';

/// Ajoute une adresse de livraison : nom, repère et point GPS facultatif.
/// Renvoie true si une adresse a été enregistrée.
Future<bool> showAddressSheet(BuildContext context) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddressForm(),
    ) ??
    false;

class _AddressForm extends StatefulWidget {
  const _AddressForm();
  @override
  State<_AddressForm> createState() => _AddressFormState();
}

class _AddressFormState extends State<_AddressForm> {
  final _label = TextEditingController();
  final _landmark = TextEditingController();
  Position? _point;
  bool _locating = false;
  String? _error;

  @override
  void dispose() {
    _label.dispose();
    _landmark.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw tr('Activez la localisation du téléphone', 'Turn on location on your phone');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
        throw tr('Autorisez la localisation dans les réglages', 'Allow location in the settings');
      }
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(timeLimit: Duration(seconds: 20)));
      if (mounted) setState(() => _point = p);
    } on String catch (message) {
      if (mounted) setState(() => _error = message);
    } catch (_) {
      if (mounted) setState(() => _error = tr('Position introuvable, réessayez', 'Position not found, try again'));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _save() async {
    final label = _label.text.trim(), landmark = _landmark.text.trim();
    if (label.isEmpty || landmark.isEmpty) {
      setState(() => _error = tr('Indiquez un nom et un repère', 'Enter a name and a landmark'));
      return;
    }
    await AppScope.read(context).addAddress(
        SavedAddress(label: label, landmark: landmark, lat: _point?.latitude, lng: _point?.longitude));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 24 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('Nouvelle adresse', 'New address'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 12),
            TextField(
              controller: _label,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: tr('Quartier ou nom (ex. Kipé · maison)', 'Area or name (e.g. Kipé · home)')),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _landmark,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: tr('Repère (ex. après la mosquée, portail bleu)', 'Landmark (e.g. past the mosque, blue gate)')),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _locating ? null : _locate,
              icon: Icon(_point == null ? Icons.my_location : Icons.check_circle, color: _point == null ? BE.blue : BE.green),
              label: Text(_locating
                  ? tr('Recherche…', 'Locating…')
                  : _point == null
                      ? tr('Utiliser ma position actuelle', 'Use my current position')
                      : tr('Position enregistrée', 'Position saved')),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: const TextStyle(color: BE.red)),
              ),
            const SizedBox(height: 12),
            FilledButton(onPressed: _save, child: Text(tr('Enregistrer l\'adresse', 'Save the address'))),
          ]),
        ),
      );
}
