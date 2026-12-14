import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/backend.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// L'application reliée au serveur (faux serveur) : aucune donnée de démonstration.
Future<AppState> server(FakeBackend b, {Role? role}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState(await LocalStore.open(), ApiClient(backend: b));
  if (role != null) {
    s.session = UserSession(phone: '622450000', name: 'T', role: role, token: 'supabase', siteId: 'taouyah');
  }
  return s;
}

PendingAction action(String type, Map<String, dynamic> p) =>
    PendingAction(id: '$type-1', type: type, payload: p, createdAt: DateTime.now());

void main() {
  group('connexion', () {
    test('code email à 6 chiffres, rôle et site donnés par le serveur', () async {
      final b = FakeBackend({
        'my_workspace': {
          'profile': {'role': 'vendeur', 'full_name': 'Saran', 'phone': '224651230000'},
          'site': {'code': 'taouyah'},
        },
      });
      final api = ApiClient(backend: b);
      expect(api.codeLength, 6);
      await api.requestOtp('saran@example.com');
      expect(b.otpEmails, ['saran@example.com']);
      final session = await api.verifyOtp('saran@example.com', '123456');
      expect(session.role, Role.vendor);
      expect(session.siteId, 'taouyah');
    });

    test('le personnel du dashboard est refusé et déconnecté', () async {
      final b = FakeBackend({
        'my_workspace': {
          'profile': {'role': 'admin'}
        }
      });
      await expectLater(ApiClient(backend: b).verifyOtp('admin@example.com', '123456'), throwsA(isA<ApiException>()));
      expect(b.signedIn, isFalse);
    });
  });

  group('envois', () {
    test('chaque type va à la bonne fonction, avec des heures en UTC', () async {
      final b = FakeBackend();
      final api = ApiClient(backend: b);
      await api.push(action('cancel', {'ref': 'BLU-1'}));
      await api.push(action('confirm', {'ref': 'BLU-1', 'bottle': 'BLU-12K-000001'}));
      await api.push(action('sale', {'scannedAt': '2026-12-08T10:00:00.000'}));
      expect(b.calls.map((c) => c.$1), ['cancel_order', 'confirm_delivery', 'app_sync']);
      expect(b.calls[1].$2, {'p_ref': 'BLU-1', 'p_bottle': 'BLU-12K-000001'});
      expect((b.calls[2].$2!['p'] as Map)['scannedAt'], endsWith('Z'));
    });

    test('refus métier rendu tel quel, panne réseau à retenter', () async {
      final refused = ApiClient(backend: FakeBackend({
        'app_sync': {'ok': false, 'message': 'Bouteille bloquée'}
      }));
      expect(await refused.push(action('sale', {})), 'Bouteille bloquée');
      final denied = ApiClient(backend: FakeBackend({'app_sync': BackendRefusal('Droits')}));
      expect(await denied.push(action('sale', {})), 'Droits');
      final down = ApiClient(backend: FakeBackend({'app_sync': Exception('réseau')}));
      await expectLater(down.push(action('sale', {})), throwsException);
    });

    test('la référence du serveur remplace la provisoire, annulation comprise', () async {
      final b = FakeBackend({
        'app_sync': {'ok': true, 'ref': 'BLU-9000'},
        'cancel_order': {'ok': true},
      });
      final s = await server(b, role: Role.client);
      s.simulateOffline = true;
      final o = await s.placeOrder(
          format: BottleFormat.kg12, address: 'Kipé', landmark: '', slot: '14h', payment: PaymentMethod.cash);
      final provisional = o.ref;
      // Une annulation mise en file avant que la commande soit partie.
      s.queue.add(action('cancel', {'ref': provisional}));
      s.simulateOffline = false;
      await s.flush();
      expect(o.ref, 'BLU-9000');
      expect(b.calls.last.$1, 'cancel_order');
      expect(b.calls.last.$2, {'p_ref': 'BLU-9000'});
    });
  });

  group('données de travail', () {
    test('aucune donnée de démonstration avant la réponse du serveur', () async {
      final s = await server(FakeBackend());
      expect(s.courses, isEmpty);
      expect(s.equipment, isEmpty);
      expect(s.restock, isNull);
      expect(s.stock.full(BottleFormat.kg12), 0);
    });

    test('courses du livreur', () async {
      final s = await server(
          FakeBackend({
            'my_workspace': {
              'courses': [
                {'ref': 'BLU-0500', 'status': 'preparee', 'client': 'Fatou', 'format': 'kg6', 'payment': 'momo'}
              ]
            }
          }),
          role: Role.driver);
      await s.refreshWorkspace();
      final c = s.courses.single;
      expect(c.status, 'ready');
      expect(c.format, BottleFormat.kg6);
      expect(c.payment, PaymentMethod.momo);
      await s.refreshWorkspace();
      expect(identical(s.courses.single, c), isTrue, reason: 'la course affichée reste la même');
    });

    test('stock, matériel et réassort du vendeur', () async {
      final s = await server(
          FakeBackend({
            'my_workspace': {
              'site': {'code': 'taouyah', 'threshold_12': 6},
              'stock': {'full_12': 9, 'empty_12': 2},
              'full_serials': ['BLU-12K-000001'],
              'equipment': [
                {'code': 'tuyau', 'name': 'Tuyau', 'kind': 'accessoire', 'quantity': 3}
              ],
              'restocks': [
                {'ref': 'R-1', 'from': 'Dépôt Kipé', 'format': 'kg12', 'expected': ['BLU-12K-000002']}
              ],
            }
          }),
          role: Role.vendor);
      await s.refreshWorkspace();
      expect(s.stock.full(BottleFormat.kg12), 9);
      expect(s.equipment.single.kind, EquipmentKind.accessory);
      expect(s.restock?.ref, 'R-1');
    });
  });
}
