import 'package:flutter/material.dart';

import '../core/i18n.dart';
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
      onSelectionChanged: (s) => AppScope.read(context).setLanguage(s.first),
    );
  }
}
