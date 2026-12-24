import 'package:blue_energy/core/theme.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/features/driver/courses_screen.dart';
import 'package:blue_energy/features/vendor/vendor_home_screen.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// Statut du téléphone au dashboard, police de l'application et petits écrans.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));
  // La vraie police : celle des tests est bien plus large et fausserait la mise en page.
  setUpAll(() => (FontLoader('Jakarta')
        ..addFont(rootBundle.load('assets/fonts/PlusJakartaSans.ttf')))
      .load());

  test('en ligne dès la connexion, hors ligne avant la déconnexion', () async {
    final b = FakeBackend({
      'my_workspace': {
        'profile': {'role': 'client', 'full_name': 'Awa', 'phone': '224661170000'},
      },
    });
    final state = AppState(await LocalStore.open(), ApiClient(backend: b));
    await state.verifyOtp('awa@exemple.com', '123456');
    await pumpEventQueue();
    List<Object?> beats() => [
          for (final c in b.calls)
            if (c.$1 == 'device_heartbeat') c.$2!['p_online']
        ];
    expect(beats(), [true]);
    await state.logout();
    expect(beats(), [true, false]);
    expect(b.signedIn, isFalse);
  });

  test('les styles nommés utilisent Jakarta', () {
    for (final s in [
      BeText.display, BeText.h1, BeText.h2, BeText.title,
      BeText.body, BeText.caption, BeText.label,
      buildTheme().textTheme.bodyMedium!,
    ]) {
      expect(s.fontFamily, 'Jakarta');
    }
  });

  for (final (name, email, screen) in [
    ('courses du livreur', 'mamadou@demo.blue-energy.gn', const CoursesScreen() as Widget),
    ('accueil du vendeur', 'saran@demo.blue-energy.gn', VendorHomeScreen(onOpenStock: () {}, onOpenSales: () {}, onOpenOrders: () {}, onOpenClients: () {})),
  ]) testWidgets('$name à 320 px avec un grand texte', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late final AppState state;
    await tester.runAsync(() async {
      state = AppState(await LocalStore.open(), ApiClient());
      await state.verifyOtp(email, '1234');
    });
    await tester.pumpWidget(AppScope(
      state: state,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.6)),
            child: child!),
        home: Scaffold(body: screen),
      ),
    ));
    await tester.pump(const Duration(seconds: 3));
    expect(tester.takeException(), isNull);
    expect(find.textContaining('%'), findsNothing);
  });
}
