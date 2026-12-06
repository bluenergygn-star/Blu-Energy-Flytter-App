import 'package:blue_energy/core/format.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/mock_data.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/data/ticket.dart';
import 'package:blue_energy/features/client/order_screen.dart';
import 'package:blue_energy/features/client/refills_screen.dart';
import 'package:blue_energy/features/driver/course_screens.dart';
import 'package:blue_energy/features/vendor/site_orders_screen.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const detendeur = OrderType(item: OrderItem.equipment, itemCode: 'detendeur', itemName: 'Détendeur', qty: 2);
const achatGaz = OrderType(mode: OrderMode.purchase);
const achatMateriel =
    OrderType(item: OrderItem.equipment, mode: OrderMode.purchase, itemCode: 'tuyau', itemName: 'Tuyau 1,5 m');

Future<AppState> app(Role role, {String? siteId}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState(await LocalStore.open(), ApiClient());
  s.session = UserSession(phone: '622450000', name: 'Aïssatou Bah', role: role, token: 't', siteId: siteId);
  s.onboardingDone = true;
  s.simulateOffline = true;
  return s;
}

Future<void> show(WidgetTester t, AppState s, Widget home) async {
  await t.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(AppScope(state: s, child: MaterialApp(home: home)));
  await t.pump();
}

/// La police des tests, très large, fait déborder certaines lignes : on ignore ces faux débordements.
void ignoreOverflow() {
  final previous = FlutterError.onError;
  FlutterError.onError = (d) {
    if (d.toString().contains('overflowed')) return;
    previous?.call(d);
  };
  addTearDown(() => FlutterError.onError = previous);
}

void main() {
  group('type de commande', () {
    test('libellés : achat ou livraison, de gaz ou de matériel', () {
      expect(const OrderType().label, 'Livraison de gaz');
      expect(achatGaz.label, 'Achat de gaz');
      expect(detendeur.label, 'Livraison de matériel');
      expect(achatMateriel.label, 'Achat de matériel');
    });

    test('ce qui est commandé et le montant', () {
      expect(const OrderType().what(BottleFormat.kg12), 'Recharge 12,5 kg');
      expect(achatGaz.what(BottleFormat.kg6), 'Gaz 6 kg');
      expect(detendeur.what(BottleFormat.kg12), 'Détendeur × 2');
      expect(achatMateriel.what(BottleFormat.kg12), 'Tuyau 1,5 m');
      expect(const OrderType().amountFor(BottleFormat.kg12), BottleFormat.kg12.price);
      expect(detendeur.amountFor(BottleFormat.kg12), 2 * 85000);
      expect(achatMateriel.amountFor(BottleFormat.kg12), 35000);
    });

    test('envoi au serveur et relecture', () {
      expect(detendeur.serverJson(),
          {'kind': 'materiel', 'mode': 'livraison', 'item': 'detendeur', 'itemName': 'Détendeur', 'qty': 2});
      expect(achatGaz.serverJson()['mode'], 'achat');
      final back = OrderType.fromJson(detendeur.toJson());
      expect(back.label, detendeur.label);
      expect(back.qty, 2);
      final row = OrderType.fromServer(
          {'kind': 'materiel', 'mode': 'achat', 'item_code': 'joint', 'item_name': 'Joint', 'item_qty': 3});
      expect(row.label, 'Achat de matériel');
      expect(row.amountFor(BottleFormat.kg12), 3 * 5000);
      // ligne ancienne, sans type : livraison de gaz
      expect(OrderType.fromServer({}).label, 'Livraison de gaz');
      expect(OrderType.fromJson(null).label, 'Livraison de gaz');
    });

    test('le type survit à l\'enregistrement d\'une commande', () {
      final o = GasOrder.fromJson(GasOrder(
        ref: 'X',
        format: BottleFormat.kg12,
        address: 'Kipé',
        landmark: '',
        slot: 'Au plus tôt',
        payment: PaymentMethod.cash,
        createdAt: DateTime(2026, 12, 1),
        type: detendeur,
        siteId: 'taouyah',
      ).toJson());
      expect(o.type.label, 'Livraison de matériel');
      expect(o.total, 170000);
      expect(o.siteId, 'taouyah');
    });
  });

  group('commande du client', () {
    test('un achat de matériel est envoyé avec son type et son point de vente', () async {
      final s = await app(Role.client);
      final o = await s.placeOrder(
          format: BottleFormat.kg12,
          address: 'Taouyah',
          landmark: '',
          slot: '14h – 16h',
          payment: PaymentMethod.cash,
          type: achatMateriel,
          siteId: 'taouyah');
      expect(o.total, 35000);
      final p = s.queue.single.payload;
      expect(p['kind'], 'materiel');
      expect(p['mode'], 'achat');
      expect(p['item'], 'tuyau');
      expect(p['site'], 'taouyah');
    });

    testWidgets('matériel + livraison : prix du matériel, bouton au bon libellé', (t) async {
      final s = await app(Role.client);
      await show(t, s, const OrderScreen());
      await t.tap(find.text('Du matériel'));
      await t.pumpAndSettle();
      expect(find.text('Matériel à remplacer'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Confirmer · livraison de matériel'), 300);
      expect(find.text(gnf(85000, withUnit: true)), findsWidgets);
      await t.tap(find.text('Confirmer · livraison de matériel'));
      await t.pumpAndSettle();
      expect(s.orders.single.type.label, 'Livraison de matériel');
      expect(s.orders.single.type.itemCode, 'detendeur');
    });

    testWidgets('achat sur place : il faut choisir un point de vente', (t) async {
      final s = await app(Role.client);
      await show(t, s, const OrderScreen());
      await t.tap(find.text('Achat sur place'));
      await t.pumpAndSettle();
      expect(find.text('Point de vente'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Heure de passage'), 300);
      expect(find.text('Heure de passage'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Confirmer · achat de gaz'), 300);
      await t.tap(find.text('Confirmer · achat de gaz'));
      await t.pumpAndSettle();
      expect(s.orders, isEmpty, reason: 'point de vente non choisi');
      expect(find.textContaining('Choisissez le point de vente'), findsOneWidget);
    });

    test('un achat avance sans livreur : reçue, prête, retirée', () async {
      final s = await app(Role.client);
      final o = await s.placeOrder(
          format: BottleFormat.kg12,
          address: 'Taouyah',
          landmark: '',
          slot: '14h – 16h',
          payment: PaymentMethod.cash,
          type: achatGaz,
          siteId: 'taouyah');
      s.advanceOrderDemo(o);
      expect(o.status, OrderStatus.prepared);
      s.advanceOrderDemo(o);
      expect(o.status, OrderStatus.closed);
    });

    test('le matériel acheté n\'est pas une recharge', () async {
      final s = await app(Role.client);
      s.orders = [
        GasOrder(
          ref: 'M',
          format: BottleFormat.kg12,
          address: 'Kipé',
          landmark: '',
          slot: 'Au plus tôt',
          payment: PaymentMethod.cash,
          createdAt: DateTime.now(),
          status: OrderStatus.closed,
          type: achatMateriel,
        ),
      ];
      expect(s.refillsDone, isEmpty);
      expect(s.refillHistory, hasLength(1));
    });

    testWidgets('l\'historique indique le type de chaque commande', (t) async {
      final s = await app(Role.client);
      s.orders = [
        GasOrder(
          ref: 'M',
          format: BottleFormat.kg12,
          address: 'Kipé',
          landmark: '',
          slot: 'Au plus tôt',
          payment: PaymentMethod.cash,
          createdAt: DateTime.now(),
          status: OrderStatus.closed,
          type: achatMateriel,
        ),
      ];
      await show(t, s, const RefillsScreen());
      await t.scrollUntilVisible(find.text('Tuyau 1,5 m'), 300);
      expect(find.textContaining('Achat de matériel'), findsOneWidget);
    });
  });

  group('tickets', () {
    test('achat : bon de retrait puis ticket d\'achat, sans adresse de livraison', () {
      final o = MockData.typedSiteOrders().firstWhere((x) => x.type.isPurchase && x.type.isGas);
      final bon = TicketData.fromSiteOrder(o);
      expect(bon.title, 'BON DE RETRAIT');
      expect(bon.info.any((e) => e.$1 == 'Type' && e.$2 == 'Achat de gaz'), isTrue);
      expect(bon.info.any((e) => e.$1 == 'Adresse'), isFalse);
      expect(bon.note, contains('à payer au retrait'));
      o.status = OrderStatus.closed;
      expect(TicketData.fromSiteOrder(o).title, 'TICKET D\'ACHAT');
    });

    test('livraison de matériel : la ligne porte la pièce, pas la recharge', () {
      final c = MockData.courses().firstWhere((x) => x.type.isEquipment);
      final t = TicketData.fromCourse(c);
      expect(t.lines.first.label, 'Détendeur');
      expect(t.info.any((e) => e.$2 == 'Livraison de matériel'), isTrue);
    });
  });

  group('vendeur', () {
    test('les commandes de démonstration couvrent les quatre types', () {
      final labels = {
        ...MockData.typedSiteOrders().map((o) => o.type.label),
        ...MockData.siteOrders().map((o) => o.type.label),
      };
      expect(labels, {'Livraison de gaz', 'Achat de gaz', 'Achat de matériel', 'Livraison de matériel'});
    });

    testWidgets('la liste affiche le type de chaque commande', (t) async {
      final s = await app(Role.vendor, siteId: 'taouyah');
      s.siteOrders = MockData.typedSiteOrders();
      await show(t, s, const SiteOrdersScreen());
      await t.pumpAndSettle();
      expect(find.text('Achat de gaz'), findsOneWidget);
      expect(find.text('Achat de matériel'), findsOneWidget);
      expect(find.text('Livraison de matériel'), findsOneWidget);
      expect(find.text('Prête à retirer'), findsOneWidget);
    });

    testWidgets('achat : détail à trois étapes et remise au client', (t) async {
      final s = await app(Role.vendor, siteId: 'taouyah');
      s.siteOrders = MockData.typedSiteOrders();
      final o = s.siteOrders.firstWhere((x) => x.ref == 'BLU-0424');
      final stock = s.equipment.firstWhere((e) => e.id == 'tuyau').quantity;
      await show(t, s, const SiteOrderDetailScreen(orderRef: 'BLU-0424'));
      await t.pumpAndSettle();
      expect(find.text('Remise au client'), findsOneWidget);
      expect(find.text('Préparée (à retirer)'), findsOneWidget);
      expect(find.text('Livreur affecté'), findsNothing);
      expect(find.text('Retrait au point de vente'), findsOneWidget);

      await t.scrollUntilVisible(find.text('Remettre au client'), 200);
      await t.tap(find.text('Remettre au client'));
      await t.pumpAndSettle();
      expect(o.status, OrderStatus.closed);
      expect(s.equipment.firstWhere((e) => e.id == 'tuyau').quantity, stock - 2);
      expect(s.queue.last.type, 'handover');
      expect(s.queue.last.payload['ref'], 'BLU-0424');
      expect(find.text('Remettre au client'), findsNothing);
    });

    test('la remise d\'une livraison est refusée : seul l\'achat se remet au comptoir', () async {
      final s = await app(Role.vendor, siteId: 'taouyah');
      final o = MockData.siteOrders().first;
      s.siteOrders = [o];
      await s.handOverSiteOrder(o);
      expect(o.status, isNot(OrderStatus.closed));
      expect(s.queue, isEmpty);
    });
  });

  group('livreur', () {
    testWidgets('livraison de matériel : type affiché, pas de scan, remise confirmée', (t) async {
      ignoreOverflow();
      final s = await app(Role.driver);
      final c = s.courses.firstWhere((x) => x.type.isEquipment);
      await show(t, s, CourseDetailScreen(course: c));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Livraison de matériel'), findsWidgets);
      expect(find.text('Scanner la bouteille et partir'), findsNothing);
      await t.scrollUntilVisible(find.text('Remettre le matériel'), 200);
      await t.tap(find.text('Remettre le matériel'));
      await t.pumpAndSettle();
      expect(find.text('Matériel remis ?'), findsOneWidget);
      await t.tap(find.text('Oui, remis'));
      await t.pumpAndSettle();
      expect(c.status, 'done');
      expect(s.queue.last.type, 'delivery');
      expect(s.queue.last.payload['kind'], 'materiel');
    });

    testWidgets('livraison de gaz : on garde le scan de la bouteille', (t) async {
      ignoreOverflow();
      final s = await app(Role.driver);
      final c = s.courses.firstWhere((x) => x.type.isGas);
      await show(t, s, CourseDetailScreen(course: c));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Livraison de gaz'), findsWidgets);
      await t.scrollUntilVisible(find.textContaining('Scanner la bouteille'), 200);
      expect(find.text('Remettre le matériel'), findsNothing);
    });
  });
}
