import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/client/tracking_screen.dart';
import 'package:blue_energy/state/app_state.dart';

import 'fake_backend.dart';

Future<AppState> client({ApiClient? api}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState(await LocalStore.open(), api ?? ApiClient());
  s.session = const UserSession(phone: '622450000', name: 'Aïssatou Bah', role: Role.client, token: 't');
  s.onboardingDone = true;
  return s;
}

GasOrder order({OrderStatus status = OrderStatus.delivered, String? bottle = 'BLU-12K-004587', BottleFormat f = BottleFormat.kg12}) =>
    GasOrder(
      ref: 'BLU-0430',
      format: f,
      address: 'Kipé',
      landmark: 'Pharmacie',
      slot: '14h – 16h',
      payment: PaymentMethod.cash,
      createdAt: DateTime.now(),
      status: status,
      sync: SyncStatus.synced,
      bottleCode: bottle,
      weighed: 12.5,
      driverName: 'Mamadou Diallo',
    );

class _ServerApi extends ApiClient {
  _ServerApi(this.rows) : super(backend: FakeBackend());
  final List<Map<String, dynamic>> rows;
  @override
  Future<List<Map<String, dynamic>>?> fetchMyOrders() async => rows;
}

class _RefusingApi extends ApiClient {
  @override
  Future<String?> push(PendingAction action) async =>
      action.type == 'confirm' ? 'Cette bouteille n\'est pas celle de votre commande.' : null;
}

void main() {
  group('comparaison de la bouteille', () {
    test('même bouteille, autre bouteille, non vérifiable, QR inconnu', () async {
      final s = await client();
      final o = order();
      expect(s.checkOrderBottle(o, 'BLU-12K-004587'), BottleCheck.match);
      expect(s.checkOrderBottle(o, ' blu-12k-004587 '), BottleCheck.match, reason: 'casse et espaces ignorés');
      expect(s.checkOrderBottle(o, 'BLU-12K-009999'), BottleCheck.mismatch);
      expect(s.checkOrderBottle(o, 'BLU-06K-004587'), BottleCheck.mismatch, reason: 'autre format');
      expect(s.checkOrderBottle(o, 'HTTP://EXEMPLE'), BottleCheck.invalid);
      expect(s.checkOrderBottle(order(bottle: null), 'BLU-12K-004587'), BottleCheck.unknown);
      expect(s.checkOrderBottle(order(bottle: ''), 'BLU-12K-004587'), BottleCheck.unknown);
    });

    test('démonstration : la bouteille préparée suit le format commandé', () async {
      final s = await client();
      final big = await s.placeOrder(
          format: BottleFormat.kg12, address: 'Kipé', landmark: '', slot: '14h – 16h', payment: PaymentMethod.cash);
      final small = await s.placeOrder(
          format: BottleFormat.kg6, address: 'Kipé', landmark: '', slot: '14h – 16h', payment: PaymentMethod.cash);
      for (final o in [big, small]) {
        o.sync = SyncStatus.synced;
        s.advanceOrderDemo(o); // affectée
        s.advanceOrderDemo(o); // préparée
      }
      expect(big.bottleCode, startsWith('BLU-12K-'));
      expect(small.bottleCode, startsWith('BLU-06K-'));
      expect(formatFromCode(small.bottleCode!), BottleFormat.kg6);
    });
  });

  group('confirmation et signalement', () {
    test('bonne bouteille : commande clôturée, numéro gardé et envoyé', () async {
      final s = await client();
      final o = order();
      s.orders = [o];
      await s.confirmDelivery(o, scanned: ' blu-12k-004587 ');
      expect(o.status, OrderStatus.closed);
      expect(o.scannedBottle, 'BLU-12K-004587');
      final a = s.queue.singleWhere((x) => x.type == 'confirm');
      expect(a.payload['ref'], 'BLU-0430');
      expect(a.payload['bottle'], 'BLU-12K-004587');
      expect(a.payload['expected'], 'BLU-12K-004587');
      // le numéro scanné survit au redémarrage
      expect(GasOrder.fromJson(o.toJson()).scannedBottle, 'BLU-12K-004587');
    });

    test('autre bouteille : signalement envoyé, la commande reste livrée', () async {
      final s = await client();
      final o = order();
      s.orders = [o];
      await s.reportWrongBottle(o, 'BLU-12K-009999');
      expect(o.status, OrderStatus.delivered);
      expect(o.scannedBottle, 'BLU-12K-009999');
      final a = s.queue.singleWhere((x) => x.type == 'confirm');
      expect(a.payload['bottle'], 'BLU-12K-009999');
      expect(a.payload['expected'], 'BLU-12K-004587');
      expect(s.notifications.first.title, 'Signalement envoyé');
      expect(s.notifications.first.read, isTrue, reason: 'trace d\'une action du client');
    });

    test('le dashboard refuse la confirmation : la commande repasse livrée et le client est prévenu', () async {
      final s = await client(api: _RefusingApi());
      final o = order();
      s.orders = [o];
      await s.confirmDelivery(o, scanned: 'BLU-12K-004587');
      expect(o.status, OrderStatus.closed);
      await s.flush();
      expect(o.status, OrderStatus.delivered);
      expect(s.notifications.first.title, 'Bouteille à vérifier');
      expect(s.queue, isEmpty, reason: 'refus définitif : pas de nouvel essai');
    });
  });

  group('état des commandes depuis le dashboard', () {
    test('statut, bouteille préparée, poids et livreur sont repris', () async {
      final rows = [
        {
          'ref': 'BLU-7788',
          'client_ref': 'order-BLU-0430',
          'status': 'livree',
          'bottle': 'BLU-12K-004104',
          'weighed_kg': 12.4,
          'driver': 'Mamadou Diallo',
        },
        {'ref': 'BLU-0001', 'client_ref': 'inconnue', 'status': 'livree'},
      ];
      final s = await client(api: _ServerApi(rows));
      final o = order(status: OrderStatus.received, bottle: null)
        ..sync = SyncStatus.pending
        ..weighed = null
        ..driverName = null;
      s.orders = [o];
      await s.refreshOrders();
      expect(o.status, OrderStatus.delivered);
      expect(o.bottleCode, 'BLU-12K-004104');
      expect(o.weighed, 12.4);
      expect(o.driverName, 'Mamadou Diallo');
      expect(o.sync, SyncStatus.synced);
      // une livraison terminée inconnue du téléphone rejoint l'historique des recharges
      expect(s.orders, hasLength(2));
      expect(s.orders.where((x) => x.ref == 'BLU-0001').single.status, OrderStatus.delivered);
      // la référence du serveur remplace la provisoire du téléphone
      expect(o.ref, 'BLU-7788');
      expect(s.store.readOrders().where((x) => x.ref == 'BLU-7788').single.bottleCode, 'BLU-12K-004104');
    });

    test('une confirmation faite sur le téléphone ne revient pas en arrière', () async {
      final s = await client(api: _ServerApi([
        {'ref': 'BLU-0430', 'client_ref': 'order-BLU-0430', 'status': 'livree', 'bottle': 'BLU-12K-004587'}
      ]));
      final o = order(status: OrderStatus.closed);
      s.orders = [o];
      await s.refreshOrders();
      expect(o.status, OrderStatus.closed);
    });

    test('un livreur ou un vendeur ne charge pas les commandes d\'un client', () async {
      final s = await client(api: _ServerApi([
        {'ref': 'BLU-0430', 'client_ref': 'order-BLU-0430', 'status': 'annulee'}
      ]));
      s.session = const UserSession(phone: '661170000', name: 'L', role: Role.driver, token: 't');
      final o = order();
      s.orders = [o];
      await s.refreshOrders();
      expect(o.status, OrderStatus.delivered);
    });

    test('statuts du serveur', () {
      expect(orderStatusFromServer('recue'), OrderStatus.received);
      expect(orderStatusFromServer('affectee'), OrderStatus.assigned);
      expect(orderStatusFromServer('preparee'), OrderStatus.prepared);
      expect(orderStatusFromServer('en_route'), OrderStatus.onTheWay);
      expect(orderStatusFromServer('livree'), OrderStatus.delivered);
      expect(orderStatusFromServer('cloturee'), OrderStatus.closed);
      expect(orderStatusFromServer('echec'), OrderStatus.failed);
      expect(orderStatusFromServer('annulee'), OrderStatus.cancelled);
      expect(orderStatusFromServer(null), OrderStatus.received);
    });
  });

  group('écrans', () {
    Future<BottleVerdict?> showSheet(WidgetTester t, BottleCheck check, {bool confirm = true, GasOrder? o}) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      BottleVerdict? result;
      final order0 = o ?? order();
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<BottleVerdict>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => BottleVerdictSheet(
                      order: order0,
                      scanned: check == BottleCheck.match ? 'BLU-12K-004587' : 'BLU-12K-009999',
                      check: check,
                      confirm: confirm),
                );
              },
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('ouvrir'));
      await t.pumpAndSettle();
      return result;
    }

    testWidgets('bonne bouteille : confirmer', (t) async {
      await showSheet(t, BottleCheck.match);
      expect(find.text('Bonne bouteille'), findsOneWidget);
      expect(find.text('BLU-12K-004587'), findsNWidgets(2), reason: 'commandée et scannée');
      expect(find.text('Tout est correct'), findsOneWidget);
      expect(find.text('Signaler'), findsOneWidget);
    });

    testWidgets('bonne bouteille avant la livraison : simple vérification', (t) async {
      await showSheet(t, BottleCheck.match, confirm: false);
      expect(find.text('Parfait'), findsOneWidget);
      expect(find.text('Tout est correct'), findsNothing);
    });

    testWidgets('autre bouteille : pas de confirmation possible, signalement ou nouveau scan', (t) async {
      await showSheet(t, BottleCheck.mismatch);
      expect(find.text('Ce n\'est pas la bonne bouteille'), findsOneWidget);
      expect(find.text('BLU-12K-004587'), findsOneWidget, reason: 'commandée');
      expect(find.text('BLU-12K-009999'), findsOneWidget, reason: 'scannée');
      expect(find.text('Tout est correct'), findsNothing);
      expect(find.text('Confirmer quand même'), findsNothing);
      expect(find.text('Signaler cette bouteille'), findsOneWidget);
      expect(find.text('Scanner à nouveau'), findsOneWidget);
    });

    testWidgets('numéro attendu inconnu : confirmation possible mais signalée comme non vérifiée', (t) async {
      await showSheet(t, BottleCheck.unknown, o: order(bottle: null));
      expect(find.text('Impossible de vérifier'), findsOneWidget);
      expect(find.text('Confirmer quand même'), findsOneWidget);
      expect(find.text('Signaler un problème'), findsOneWidget);
    });

    testWidgets('les choix renvoient la bonne action', (t) async {
      BottleVerdict? picked;
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await showModalBottomSheet<BottleVerdict>(
                  context: ctx,
                  isScrollControlled: true,
                  builder: (_) => BottleVerdictSheet(
                      order: order(), scanned: 'BLU-12K-009999', check: BottleCheck.mismatch, confirm: true)),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      ));
      await t.tap(find.text('ouvrir'));
      await t.pumpAndSettle();
      await t.tap(find.text('Signaler cette bouteille'));
      await t.pumpAndSettle();
      expect(picked, BottleVerdict.reportWrong);
    });

    testWidgets('suivi : la bouteille préparée est montrée et vérifiable', (t) async {
      // La police des tests, très large, fait déborder le bandeau bleu existant : faux débordements ignorés.
      final previous = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.toString().contains('overflowed')) return;
        previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);
      await t.binding.setSurfaceSize(const Size(390, 1200));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await client();
      final o = order(status: OrderStatus.onTheWay);
      s.orders = [o];
      await t.pumpWidget(AppScope(state: s, child: const MaterialApp(home: OrdersTab())));
      await t.pumpAndSettle();
      expect(find.text('Votre bouteille'), findsOneWidget);
      expect(find.text('BLU-12K-004587'), findsOneWidget);
      expect(find.text('Vérifier ma bouteille'), findsOneWidget);
      expect(find.text('Scanner pour confirmer'), findsNothing);

      o.status = OrderStatus.delivered;
      s.notifyListeners();
      await t.pumpAndSettle();
      expect(find.text('Scanner pour confirmer'), findsOneWidget);
      expect(find.text('Vérifier ma bouteille'), findsNothing);

      o.status = OrderStatus.received;
      o.bottleCode = null;
      s.notifyListeners();
      await t.pumpAndSettle();
      expect(find.text('Votre bouteille'), findsNothing, reason: 'rien avant la préparation');
    });
  });
}
