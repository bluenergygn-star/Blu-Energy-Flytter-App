import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// Choix du rôle : un client entre seul, un livreur ou vendeur attend l'administrateur.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<AppState> open(FakeBackend b) async =>
      AppState(await LocalStore.open(), ApiClient(backend: b));

  Map<String, dynamic> workspace(String role, {String? field}) => {
        'profile': {
          'role': role,
          'field_role': field,
          'full_name': 'Mamadou Diallo',
          'phone': '224661170000',
        },
      };

  test('un client n\'a aucun choix à faire', () async {
    final state = await open(FakeBackend({'my_workspace': workspace('client')}));
    var asked = false;
    await state.verifyOtp('awa@exemple.com', '123456', chooseRole: (_) async {
      asked = true;
      return null;
    });
    expect(asked, isFalse);
    expect(state.session!.role, Role.client);
  });

  test('un livreur confirmé choisit entre client et livreur', () async {
    final b = FakeBackend({
      'my_workspace': workspace('livreur', field: 'livreur'),
      'choose_role': {'ok': true},
    });
    final state = await open(b);
    List<Role>? offered;
    await state.verifyOtp('m@exemple.com', '123456', chooseRole: (c) async {
      offered = c;
      return Role.client;
    });
    expect(offered, [Role.client, Role.driver]);
    expect(b.calls.where((c) => c.$1 == 'choose_role').single.$2, {'p_role': 'client'});
  });

  test('garder son espace ne change rien sur le serveur', () async {
    final b = FakeBackend({'my_workspace': workspace('livreur', field: 'livreur')});
    final state = await open(b);
    await state.verifyOtp('m@exemple.com', '123456', chooseRole: (_) async => Role.driver);
    expect(state.session!.role, Role.driver);
    expect(b.calls.where((c) => c.$1 == 'choose_role'), isEmpty);
  });

  test('choix annulé : pas de session', () async {
    final b = FakeBackend({'my_workspace': workspace('livreur', field: 'livreur')});
    final state = await open(b);
    await state.verifyOtp('m@exemple.com', '123456', chooseRole: (_) async => null);
    expect(state.session, isNull);
    expect(b.signedIn, isFalse);
  });

  for (final (stay, expected) in [(false, Role.client), (true, Role.driver)]) {
    test('livraisons en cours, reste livreur : $stay', () async {
      final b = FakeBackend({
        'my_workspace': {
          ...workspace('livreur', field: 'livreur'),
          'courses': [
            {'ref': 'BE-1', 'status': 'affectee'},
            {'ref': 'BE-2', 'status': 'en_route'},
          ],
        },
        'choose_role': {'ok': true},
      });
      final state = await open(b);
      int? warned;
      await state.verifyOtp('m@exemple.com', '123456',
          chooseRole: (_) async => Role.client,
          confirmLeaveDeliveries: (n) async {
            warned = n;
            return !stay;
          });
      expect(warned, 2);
      expect(b.calls.where((c) => c.$1 == 'choose_role').length, expected == Role.client ? 1 : 0);
    });
  }

  test('demande refusée : le compte peut s\'inscrire à nouveau', () async {
    final b = FakeBackend({
      'my_workspace': null,
      'my_role_request': {'role': 'livreur', 'status': 'rejected'},
    });
    final state = await open(b);
    await expectLater(state.verifyOtp('n@exemple.com', '123456'), throwsA(isA<ProfileNeeded>()));
    expect(state.api.requestRejected, isTrue);
    expect(b.signedIn, isTrue);
  });

  test('demande en attente : aucun accès', () async {
    final b = FakeBackend({
      'my_workspace': null,
      'my_role_request': {'role': 'livreur', 'status': 'pending'},
    });
    final state = await open(b);
    await expectLater(state.verifyOtp('n@exemple.com', '123456'), throwsA(isA<ApiException>()));
    expect(state.session, isNull);
    expect(b.signedIn, isFalse);
  });

  test('la demande de livreur part sans ouvrir de session', () async {
    final b = FakeBackend({'request_staff_role': {'ok': true}});
    final state = await open(b);
    await state.requestStaffRole('Alpha Barry', '661170001', Role.driver);
    expect(b.calls.single.$2,
        {'p_full_name': 'Alpha Barry', 'p_phone': '661170001', 'p_role': 'livreur'});
    expect(state.session, isNull);
    expect(b.signedIn, isFalse);
  });
}
