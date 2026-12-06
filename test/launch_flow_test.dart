import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/app.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/state/app_state.dart';

Future<AppState> _boot(WidgetTester t, Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  final state = AppState(await LocalStore.open(), ApiClient());
  // init() démarre des minuteurs de synchronisation : on ne l'appelle pas,
  // on lit seulement l'état utile au lancement.
  state.onboardingDone = state.store.onboardingDone;
  await t.binding.setSurfaceSize(const Size(360, 640));
  await t.pumpWidget(AppScope(state: state, child: const BlueEnergyApp()));
  return state;
}

void main() {
  testWidgets('premier lancement : départ → présentation → connexion', (t) async {
    final state = await _boot(t, {});

    // Écran de départ
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('Blue Energy SARL · Conakry'), findsOneWidget);

    // Fin du départ → présentation
    await t.pump(const Duration(milliseconds: 2000));
    await t.pumpAndSettle();
    expect(find.text('Votre gaz, livré chez vous'), findsOneWidget);
    expect(find.text('Suivant'), findsOneWidget);

    await t.tap(find.text('Suivant'));
    await t.pumpAndSettle();
    expect(find.text('Livré. Pesé. Sécurisé.'), findsWidgets);
    await t.tap(find.text('Suivant'));
    await t.pumpAndSettle();
    expect(find.text('Commencer'), findsOneWidget);

    await t.tap(find.text('Commencer'));
    await t.pumpAndSettle();
    expect(state.onboardingDone, isTrue);

    // Connexion avec choix de profil visible
    expect(find.text('Choisissez un profil'), findsOneWidget);
    expect(find.text('Client'), findsOneWidget);
    expect(find.text('Livreur'), findsOneWidget);
    expect(find.text('Vendeur'), findsOneWidget);

    await t.tap(find.text('Livreur'));
    await t.pumpAndSettle();
    expect(find.text('Continuer'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('lancements suivants : départ puis connexion, sans présentation', (t) async {
    await _boot(t, {'onboarding_done': true});
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('Blue Energy SARL · Conakry'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 2000));
    await t.pumpAndSettle();
    expect(find.text('Votre gaz, livré chez vous'), findsNothing);
    expect(find.text('Choisissez un profil'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
