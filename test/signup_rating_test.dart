import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

void main() {
  group('inscription d’un nouveau client', () {
    test('sans profil, le code email ne déconnecte pas', () async {
      final b = FakeBackend({'my_workspace': null});
      await expectLater(ApiClient(backend: b).verifyOtp('a@b.gn', '123456'),
          throwsA(isA<ProfileNeeded>()));
      expect(b.signedIn, isTrue);
    });

    test('create_client_profile ouvre ensuite l’espace client', () async {
      final b = FakeBackend({
        'create_client_profile': {'ok': true},
        'my_workspace': {
          'profile': {'role': 'client', 'phone': '224622000000', 'full_name': 'Awa'}
        },
      });
      final s = await ApiClient(backend: b).createClientProfile('Awa', '622000000');
      expect(b.calls.first.$2, {'p_full_name': 'Awa', 'p_phone': '622000000'});
      expect(s.role, Role.client);
      expect(s.phone, '622000000');
    });

    test('un refus garde son code et son message', () async {
      final b = FakeBackend({
        'create_client_profile': {'ok': false, 'code': 'phone_known', 'message': 'Numéro connu'}
      });
      await expectLater(
          ApiClient(backend: b).createClientProfile('Awa', '622000000'),
          throwsA(isA<SignUpRefused>()
              .having((e) => e.code, 'code', 'phone_known')
              .having((e) => e.message, 'message', 'Numéro connu')));
    });
  });

  group('note après la livraison', () {
    test('rate_order reçoit la référence, les étoiles et le commentaire', () async {
      final b = FakeBackend({'rate_order': {'ok': true}});
      await ApiClient(backend: b).rateOrder('BLU-0403', 4, '');
      expect(b.calls.single.$2, {'p_ref': 'BLU-0403', 'p_rating': 4, 'p_comment': null});
    });

    test('le message de refus du serveur est montré', () async {
      final b = FakeBackend({'rate_order': {'ok': false, 'message': 'Pas encore livrée'}});
      await expectLater(ApiClient(backend: b).rateOrder('BLU-0403', 4, 'ok'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Pas encore livrée')));
    });

    test('la note n’est proposée que si le serveur la gère', () {
      final row = {'ref': 'BLU-1', 'status': 'livree', 'created_at': '2026-12-09T10:00:00Z'};
      expect(GasOrder.fromServer(row).ratingOpen, isFalse);
      final o = GasOrder.fromServer({...row, 'client_rating': null, 'client_comment': null});
      expect(o.ratingOpen, isTrue);
      o.rating = 5;
      expect(GasOrder.fromJson(o.toJson()).rating, 5);
    });
  });
}
