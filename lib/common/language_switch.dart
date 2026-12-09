import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/theme.dart';
import '../state/app_state.dart';

/// Choix de la langue, à la connexion et dans « Mon compte ».
class LanguageSwitch extends StatelessWidget {
  const LanguageSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<String>(
      segments: const [
        ButtonSegment(value: 'fr', label: Text('Français')),
        ButtonSegment(value: 'en', label: Text('English')),
      ],
      selected: {appLanguage.value},
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        backgroundColor: Colors.white,
        foregroundColor: BE.muted,
        selectedBackgroundColor: BE.blue,
        selectedForegroundColor: Colors.white,
        side: const BorderSide(color: BE.border),
        textStyle: const TextStyle(fontFamily: 'Jakarta', fontSize: 13, fontWeight: FontWeight.w700),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 12),
      ),
      onSelectionChanged: (s) => AppScope.read(context).setLanguage(s.first),
    );
  }
}
