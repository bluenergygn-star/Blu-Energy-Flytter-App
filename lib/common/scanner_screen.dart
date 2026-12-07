import '../core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../core/theme.dart';

/// Écran de scan plein écran, réutilisé par les trois espaces.
/// Retourne le texte du QR lu (ou saisi à la main) via Navigator.pop.
///
/// La saisie manuelle sert quand la collerette est abîmée, et pour tester
/// sur un émulateur sans caméra.
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    required this.title,
    required this.hint,
    this.validator,
  });

  final String title;
  final String hint;

  /// Retourne un message d'erreur pour refuser un code (le scan continue).
  final String? Function(String code)? validator;

  static Future<String?> open(BuildContext context,
          {required String title, required String hint, String? Function(String)? validator}) =>
      Navigator.of(context).push<String>(MaterialPageRoute(
          builder: (_) => ScannerScreen(title: title, hint: hint, validator: validator)));

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _controller = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  bool _handled = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _accept(String raw) {
    if (_handled) return;
    final code = raw.trim().toUpperCase();
    final err = widget.validator?.call(code);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    _handled = true;
    Navigator.of(context).pop(code);
  }

  Future<void> _manual() async {
    final ctrl = TextEditingController(text: 'BLU-12K-');
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('Saisir le numéro', 'Enter the number')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'BLU-12K-004587'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Annuler', 'Cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(tr('Valider', 'OK'))),
        ],
      ),
    );
    if (code != null && code.trim().isNotEmpty) _accept(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BE.dark,
      body: Stack(children: [
        Positioned.fill(
          child: MobileScanner(
            controller: _controller,
            onDetect: (capture) {
              for (final b in capture.barcodes) {
                final v = b.rawValue;
                if (v != null && v.isNotEmpty) {
                  _accept(v);
                  break;
                }
              }
            },
          ),
        ),
        // Cadre de visée
        Center(
          child: Container(
            width: 250,
            height: 250,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white, width: 3),
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              _CircleBtn(Icons.close, () => Navigator.pop(context)),
              Expanded(
                child: Text(widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
              ),
              _CircleBtn(Icons.flash_on, () => _controller.toggleTorch()),
            ]),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_error != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                        color: BE.red, borderRadius: BorderRadius.circular(12)),
                    child: Text(_error!, style: const TextStyle(color: Colors.white)),
                  ),
                Text(widget.hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFFC9D0DA), fontSize: 14)),
                const SizedBox(height: 14),
                TextButton.icon(
                  onPressed: _manual,
                  icon: const Icon(Icons.keyboard, color: Colors.white),
                  label: Text(tr('Saisir le numéro à la main', 'Enter the number by hand'),
                      style: const TextStyle(color: Colors.white)),
                ),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

class _CircleBtn extends StatelessWidget {
  const _CircleBtn(this.icon, this.onTap);
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white.withAlpha(36),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white)),
        ),
      );
}
