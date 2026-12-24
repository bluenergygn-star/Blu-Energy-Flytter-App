import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/auth/login_screen.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// « Essayer la démo » : choix d'un espace sans email ni code, sans appel au serveur.
void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final (label, role) in [
    ('Client', Role.client),
    ('Livreur', Role.driver),
    ('Vendeur', Role.vendor),
  ]) {
    testWidgets('choisir « $label » ouvre cet espace en démonstration', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final b = FakeBackend();
      final state = AppState(await LocalStore.open(), ApiClient(backend: b));
      await tester.pumpWidget(AppScope(
          state: state, child: const MaterialApp(home: LoginScreen())));
      await tester.pump(const Duration(seconds: 2));

      await tester.ensureVisible(find.text('Essayer la démo'));
      await tester.tap(find.text('Essayer la démo'));
      await tester.pump(); // ouvre la feuille
      await tester.pump(const Duration(seconds: 1)); // fin de son animation
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));

      expect(state.session!.role, role);
      expect(state.api.isDemo, isTrue);
      expect(b.otpEmails, isEmpty);
      expect(b.calls, isEmpty);
      await tester.pumpWidget(const SizedBox());
      state.dispose();
    });
  }
}
