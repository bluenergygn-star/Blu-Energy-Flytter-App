import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/app.dart';
import 'package:blue_energy/core/i18n.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/state/app_state.dart';

void main() {
  tearDown(() => appLanguage.value = 'fr');

  testWidgets('le choix « English » traduit l’écran et est enregistré', (t) async {
    SharedPreferences.setMockInitialValues({'onboarding_done': true});
    final state = AppState(await LocalStore.open(), ApiClient());
    state.onboardingDone = true;
    await t.binding.setSurfaceSize(const Size(360, 640));
    await t.pumpWidget(AppScope(state: state, child: const BlueEnergyApp()));
    await t.pump(const Duration(milliseconds: 3500));
    await t.pumpAndSettle();

    await t.ensureVisible(find.text('English'));
    await t.tap(find.text('English'));
    await t.pumpAndSettle();

    expect(find.text('Choose a profile'), findsOneWidget);
    expect(find.text('Choisissez un profil'), findsNothing);
    expect(find.text('Driver'), findsOneWidget);
    expect(state.store.language, 'en');
    expect(t.takeException(), isNull);
  });
}
