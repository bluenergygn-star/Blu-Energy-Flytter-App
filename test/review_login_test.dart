import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// Accès des examinateurs Google Play : données d'essai seulement, rien ne part au serveur.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppState> open(FakeBackend b) async =>
      AppState(await LocalStore.open(), ApiClient(backend: b));

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('chaque adresse ouvre son espace sans aucun appel au serveur', () async {
    for (final (email, role) in [
      ('client@review.blue-energy.gn', Role.client),
      ('driver@review.blue-energy.gn', Role.driver),
      (' Seller@Review.blue-energy.gn ', Role.vendor),
    ]) {
      SharedPreferences.setMockInitialValues({});
      final b = FakeBackend();
      final state = await open(b);
      await state.requestOtp(email);
      await state.verifyOtp(email, ApiClient.reviewCode);
      expect(state.session!.role, role);
      expect(state.api.isDemo, isTrue);
      expect(b.otpEmails, isEmpty);
      expect(b.calls, isEmpty);
    }
  });

  test('un mauvais code est refusé', () async {
    final state = await open(FakeBackend());
    await expectLater(state.verifyOtp('client@review.blue-energy.gn', '000000'),
        throwsA(isA<ApiException>()));
    expect(state.session, isNull);
    expect(state.api.isDemo, isFalse);
  });

  test('une autre adresse passe toujours par le serveur', () async {
    final b = FakeBackend();
    final state = await open(b);
    await state.requestOtp('awa@exemple.com');
    expect(b.otpEmails, ['awa@exemple.com']);
    expect(state.api.codeLength, 6);
  });

  test('le compte examinateur reste ouvert au redémarrage', () async {
    final first = await open(FakeBackend());
    await first.verifyOtp('client@review.blue-energy.gn', ApiClient.reviewCode);

    final b = FakeBackend()..signedIn = false;
    final state = await open(b);
    await state.init();
    expect(state.session!.role, Role.client);
    expect(state.api.isDemo, isTrue);
    expect(state.orders, isNotEmpty);
    expect(b.calls, isEmpty);
    state.dispose();
  });

  test('après déconnexion, plus aucune donnée d\'essai', () async {
    final state = await open(FakeBackend());
    await state.verifyOtp('client@review.blue-energy.gn', ApiClient.reviewCode);
    expect(state.orders, isNotEmpty);
    await state.logout();
    expect(state.api.isDemo, isFalse);
    expect(state.orders, isEmpty);
    expect(state.courses, isEmpty);
    expect(state.myBottle, isNull);
    expect(state.store.readOrders(), isEmpty);
  });
}
