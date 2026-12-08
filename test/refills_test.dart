import 'package:blue_energy/core/format.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/mock_data.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/client/order_screen.dart';
import 'package:blue_energy/features/client/refills_screen.dart';
import 'package:blue_energy/state/app_state.dart';

import 'fake_backend.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

GasOrder refill(String ref, int daysAgo,
        {OrderStatus status = OrderStatus.closed, BottleFormat f = BottleFormat.kg12}) =>
    GasOrder(
      ref: ref,
      format: f,
      address: 'Kipé',
      landmark: '',
      slot: '14h – 16h',
      payment: PaymentMethod.cash,
      createdAt: DateTime.now().subtract(Duration(days: daysAgo)),
      status: status,
      sync: SyncStatus.synced,
      bottleCode: 'BLU-12K-004587',
      weighed: 12.5,
    );

Future<AppState> client({ApiClient? api}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState(await LocalStore.open(), api ?? ApiClient());
  s.session = const UserSession(phone: '622450000', name: 'Aïssatou Bah', role: Role.client, token: 't');
  s.onboardingDone = true;
  s.simulateOffline = true;
  return s;
}

class _ServerApi extends ApiClient {
  _ServerApi(this.rows) : super(backend: FakeBackend());
  final List<Map<String, dynamic>> rows;
  @override
  Future<List<Map<String, dynamic>>?> fetchMyOrders() async => rows;
}

void main() {
  group('historique et habitudes', () {
    test('sans recharge : rien à compter, format habituel 12,5 kg', () async {
      final s = await client();
      expect(s.refillsDone, isEmpty);
      expect(s.lastRefill, isNull);
      expect(s.refillEveryDays, isNull);
      expect(s.nextRefillEstimate, isNull);
      expect(s.usualFormat, BottleFormat.kg12);
      expect(s.refillsSpent, 0);
    });

    test('recharges livrées, plus récente d\'abord ; la commande en cours n\'est pas comptée', () async {
      final s = await client();
      s.orders = [
        refill('A', 60, f: BottleFormat.kg6),
        refill('B', 30),
        refill('C', 0, status: OrderStatus.onTheWay),
        refill('D', 5, status: OrderStatus.cancelled),
      ];
      expect(s.refillsDone.map((o) => o.ref), ['B', 'A']);
      expect(s.lastRefill!.ref, 'B');
      expect(s.refillsSpent, BottleFormat.kg12.price + BottleFormat.kg6.price);
      // historique : tout sauf la commande en cours, récent d'abord
      expect(s.refillHistory.map((o) => o.ref), ['D', 'B', 'A']);
      expect(s.usualFormat, BottleFormat.kg12);
    });

    test('fréquence moyenne et date prévue de la prochaine recharge', () async {
      final s = await client();
      s.orders = [refill('A', 60), refill('B', 30), refill('C', 10)];
      expect(s.refillEveryDays, 25); // 50 jours / 2 intervalles
      final next = s.nextRefillEstimate!;
      expect(next.difference(s.lastRefill!.createdAt).inDays, 25);
    });

    test('une seule recharge : pas de fréquence', () async {
      final s = await client();
      s.orders = [refill('A', 12)];
      expect(s.refillEveryDays, isNull);
    });

    test('démonstration : trois recharges passées pour la cliente', () {
      final p = MockData.pastRefills();
      expect(p, hasLength(3));
      expect(p.every((o) => o.status == OrderStatus.closed && o.bottleCode != null), isTrue);
      expect(p.first.createdAt.isBefore(p.last.createdAt), isTrue);
    });
  });

  group('historique retrouvé sur le serveur', () {
    test('les livraisons terminées inconnues du téléphone sont reprises, pas les commandes en cours', () async {
      final rows = [
        {
          'ref': 'BLU-0371', 'client_ref': 'whatsapp-1', 'status': 'cloturee', 'format': 'kg12',
          'bottle': 'BLU-12K-004311', 'weighed_kg': 12.4, 'driver': 'Sekou Touré',
          'created_at': '2026-10-01T10:00:00Z', 'area': 'Kipé', 'landmark': 'Pharmacie', 'slot': '10h – 12h',
          'payment': 'orange_money', 'amount': 143500,
        },
        {'ref': 'BLU-0399', 'client_ref': 'x', 'status': 'en_route', 'format': 'kg6', 'created_at': '2026-12-06T10:00:00Z'},
      ];
      final s = await client(api: _ServerApi(rows));
      s.simulateOffline = false;
      s.orders = [refill('BLU-0100', 3)];
      await s.refreshOrders();
      expect(s.orders.map((o) => o.ref), ['BLU-0371', 'BLU-0100']); // trié par date
      final o = s.orders.first;
      expect(o.status, OrderStatus.closed);
      expect(o.payment, PaymentMethod.orangeMoney);
      expect(o.weighed, 12.4);
      expect(o.address, 'Kipé');
      expect(o.sync, SyncStatus.synced);
      expect(s.store.readOrders(), hasLength(2));
      // un deuxième passage ne crée pas de doublon
      await s.refreshOrders();
      expect(s.orders, hasLength(2));
    });
  });

  group('écrans', () {
    Future<void> show(WidgetTester t, AppState s, Widget home) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(AppScope(state: s, child: MaterialApp(home: home)));
      await t.pump();
    }

    testWidgets('mes recharges : bouton, résumé et historique', (t) async {
      final s = await client();
      s.orders = MockData.pastRefills();
      await show(t, s, const RefillsScreen());
      expect(find.text('Mes recharges'), findsOneWidget);
      expect(find.text('Demander une recharge'), findsOneWidget);
      expect(find.text('Historique des recharges'), findsOneWidget);
      expect(find.text('Recharge 12,5 kg'), findsNWidgets(3));
      expect(find.text('3'), findsOneWidget); // nombre de recharges
      expect(find.text('Clôturée'), findsNWidgets(3));
      expect(t.takeException(), isNull);
    });

    testWidgets('sans recharge : message vide, bouton disponible', (t) async {
      final s = await client();
      await show(t, s, const RefillsScreen());
      expect(find.text('Pas encore de recharge'), findsOneWidget);
      expect(find.textContaining('Vos recharges apparaîtront ici'), findsOneWidget);
      expect(find.text('Demander une recharge'), findsOneWidget);
    });

    testWidgets('recharge en cours : suivi à la place du bouton de demande', (t) async {
      final s = await client();
      s.orders = [refill('BLU-0431', 0, status: OrderStatus.onTheWay)];
      await show(t, s, RefillsScreen(onTracking: () {}));
      expect(find.text('Recharge en cours · BLU-0431'), findsOneWidget);
      expect(find.text('Suivre'), findsOneWidget);
      expect(find.text('Demander une recharge'), findsNothing);
    });

    testWidgets('demander une recharge ouvre la commande, au format habituel', (t) async {
      final s = await client();
      s.orders = [refill('A', 20, f: BottleFormat.kg6)];
      await show(t, s, const RefillsScreen());
      await t.tap(find.text('Demander une recharge'));
      await t.pumpAndSettle();
      expect(find.byType(OrderScreen), findsOneWidget);
      await t.scrollUntilVisible(find.text('Envoyer ma demande de recharge'), 300);
      expect(find.text('Envoyer ma demande de recharge'), findsOneWidget);
      // le format 6 kg est déjà choisi : le total est celui d'une 6 kg
      expect(find.text(gnf(BottleFormat.kg6.price, withUnit: true)), findsOneWidget);
    });

    testWidgets('la demande de recharge crée une commande', (t) async {
      final s = await client();
      await show(t, s, const OrderScreen(refill: true));
      expect(find.text('Demander une recharge'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Envoyer ma demande de recharge'), 300);
      await t.tap(find.text('Envoyer ma demande de recharge'));
      await t.pumpAndSettle();
      expect(s.orders, hasLength(1));
      expect(s.queue.single.type, 'order');
    });
  });
}
