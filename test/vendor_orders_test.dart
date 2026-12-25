import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/common/ticket_screen.dart';
import 'package:blue_energy/core/format.dart';
import 'package:blue_energy/core/widgets.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/mock_data.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/data/ticket.dart';
import 'package:blue_energy/features/vendor/clients_screen.dart';
import 'package:blue_energy/features/vendor/site_orders_screen.dart';
import 'package:blue_energy/features/vendor/sale_screens.dart';
import 'package:blue_energy/features/vendor/vendor_shell.dart';
import 'package:blue_energy/state/app_state.dart';

import 'package:blue_energy/features/vendor/stock_screen.dart';

import 'fake_backend.dart';

/// Vendeur connecté, avec les commandes et ventes de démonstration.
/// `init()` n'est pas appelé (minuteurs et plugin réseau inutiles ici).
Future<AppState> vendor({bool seed = true}) async {
  SharedPreferences.setMockInitialValues({});
  final s = AppState(await LocalStore.open(), ApiClient());
  s.session = const UserSession(
      phone: '651230000', name: 'Saran Keïta', role: Role.vendor, token: 'demo', siteId: 'taouyah');
  s.onboardingDone = true;
  if (seed) {
    s.siteOrders = MockData.siteOrders();
    s.sales = MockData.vendorSalesSeed('taouyah', '651230000');
  }
  return s;
}

SiteOrder order(String ref, String phone, {OrderStatus status = OrderStatus.received, String name = 'Client'}) =>
    SiteOrder(
      ref: ref,
      clientName: name,
      clientPhone: phone,
      format: BottleFormat.kg12,
      area: 'Kipé',
      landmark: '',
      slot: '14h – 16h',
      payment: PaymentMethod.cash,
      createdAt: DateTime.now(),
      status: status,
    );

class _ServerApi extends ApiClient {
  _ServerApi(this.rows) : super(backend: FakeBackend());
  final List<SiteOrder> rows;
  @override
  Future<List<SiteOrder>?> fetchSiteOrders() async => rows;
}

class _BrokenApi extends ApiClient {
  _BrokenApi() : super(backend: FakeBackend());
  @override
  Future<List<SiteOrder>?> fetchSiteOrders() async => throw ApiException('hors réseau');
}

/// Icône de la barre de navigation du vendeur.
Finder nav(IconData icon) => find.descendant(of: find.byType(ScanNavBar), matching: find.byIcon(icon));

Widget host(AppState s, Widget home) => AppScope(state: s, child: MaterialApp(home: home));

void main() {
  testWidgets('equipment request queues offline without reporting a fault', (t) async {
    final s = await vendor();
    s.simulateOffline = true;
    final item = s.equipment.first;
    final before = (item.ok, item.quantity);
    await t.pumpWidget(host(s, const StockScreen()));
    await t.tap(find.text('Matériel'));
    await t.pumpAndSettle();
    final request = find.text('Demander du matériel');
    await t.drag(find.byType(ListView).last, const Offset(0, -400));
    await t.pumpAndSettle();
    await t.ensureVisible(request);
    await t.tap(request);
    await t.pumpAndSettle();
    await t.tap(find.byType(DropdownButtonFormField<String>));
    await t.pumpAndSettle();
    await t.tap(find.text(item.name).last);
    await t.pumpAndSettle();
    final qty = find.byKey(const ValueKey('equipmentQuantity'));
    await t.enterText(qty, '0');
    await t.tap(find.text('Envoyer la demande'));
    await t.pumpAndSettle();
    expect(s.queue, isEmpty);
    await t.enterText(qty, '3');
    await t.tap(find.text('Envoyer la demande'));
    await t.pumpAndSettle();
    expect(s.queue.single.payload['note'], '3 × ${item.name}');
    expect(s.queue.single.payload['equipment'], 'Demande de matériel');
    expect((item.ok, item.quantity), before);
  });

  group('commandes du site', () {
    test('états : en cours, livrée, annulée', () {
      expect(order('A', '1').open, isTrue);
      expect(order('A', '1', status: OrderStatus.onTheWay).open, isTrue);
      expect(order('A', '1', status: OrderStatus.delivered).open, isFalse);
      expect(order('A', '1', status: OrderStatus.delivered).done, isTrue);
      expect(order('A', '1', status: OrderStatus.cancelled).open, isFalse);
      expect(order('A', '1', status: OrderStatus.cancelled).step, -1);
      expect(order('A', '1', status: OrderStatus.prepared).step, 2);
      expect(order('A', '1', status: OrderStatus.closed).step, 4);
    });

    test('enregistrement et relecture', () {
      final o = MockData.siteOrders().firstWhere((x) => x.status == OrderStatus.closed);
      final back = SiteOrder.fromJson(o.toJson());
      expect(back.ref, o.ref);
      expect(back.status, OrderStatus.closed);
      expect(back.deliveredAt, isNotNull);
      expect(back.weighed, 12.5);
      expect(back.bottleCode, o.bottleCode);
    });

    test('ligne du serveur : statuts français, numéro sans indicatif', () {
      final o = SiteOrder.fromServer({
        'ref': 'BLU-0412',
        'status': 'en_route',
        'format': 'kg12',
        'payment': 'orange_money',
        'client': 'Aïssatou Bah',
        'phone': '622450000',
        'area': 'Kipé',
        'landmark': 'Pharmacie',
        'slot': '14h – 16h',
        'driver': 'Mamadou Diallo',
        'bottle': 'BLU-12K-004104',
        'weighed_kg': 12.5,
        'created_at': '2026-12-07T10:00:00Z',
        'delivered_at': null,
      });
      expect(o.status, OrderStatus.onTheWay);
      expect(o.payment, PaymentMethod.orangeMoney);
      expect(o.clientName, 'Aïssatou Bah');
      expect(o.clientPhone, '622450000');
      expect(o.driverName, 'Mamadou Diallo');
      expect(o.deliveredAt, isNull);
      expect(SiteOrder.fromServer({'ref': 'X', 'status': 'annulee', 'created_at': '2026-12-07T10:00:00Z'}).status,
          OrderStatus.cancelled);
      expect(SiteOrder.fromServer({'ref': 'X', 'status': 'inconnu', 'created_at': '2026-12-07T10:00:00Z'}).status,
          OrderStatus.received, reason: 'statut inconnu : repli sûr');
    });

    test('un changement de statut prévient le vendeur et se garde', () async {
      final s = await vendor();
      final o = s.siteOrders.firstWhere((x) => x.ref == 'BLU-0419');
      expect(o.status, OrderStatus.received);
      s.onSiteOrderStatus(o, OrderStatus.assigned);
      s.onSiteOrderStatus(o, OrderStatus.assigned); // répété : sans effet
      expect(o.status, OrderStatus.assigned);
      expect(s.notifications.where((n) => n.kind == NotifKind.siteOrder), hasLength(1));
      expect(s.notifications.first.title, 'Livreur affecté');
      expect(s.notifications.first.ref, 'BLU-0419');

      s.onSiteOrderStatus(o, OrderStatus.delivered);
      expect(o.deliveredAt, isNotNull);
      expect(s.notifications.first.title, 'Commande livrée');

      s.onSiteOrderStatus(s.siteOrders.firstWhere((x) => x.ref == 'BLU-0415'), OrderStatus.cancelled);
      expect(s.notifications.first.title, 'Commande annulée');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(s.store.readSiteOrders().firstWhere((x) => x.ref == 'BLU-0419').status, OrderStatus.delivered);
    });

    test('commandes en cours : les plus récentes d\'abord, sans les terminées', () async {
      final s = await vendor();
      final open = s.siteOrdersOpen;
      expect(open.map((o) => o.ref), ['BLU-0419', 'BLU-0415', 'BLU-0412']);
      expect(open.every((o) => o.open), isTrue);
    });

    test('démonstration : nouvelle commande, puis avancement', () async {
      final s = await vendor(seed: false);
      s.simulateSiteOrder();
      expect(s.siteOrders, hasLength(1));
      expect(s.siteOrders.first.status, OrderStatus.received);
      expect(s.notifications.first.kind, NotifKind.siteOrder);
      expect(s.notifications.first.title, 'Commande reçue');
      s.simulateSiteOrder();
      expect(s.siteOrders, hasLength(1));
      expect(s.siteOrders.first.status, OrderStatus.assigned);
    });

    test('le bouton « simuler un événement » du vendeur finit par une commande', () async {
      final s = await vendor();
      final before = s.siteOrders.length;
      for (var i = 0; i < 4; i++) {
        s.simulateEvent();
      }
      expect(s.notifications.any((n) => n.kind == NotifKind.siteOrder), isTrue);
      expect(s.siteOrders.length, greaterThanOrEqualTo(before));
    });
  });

  group('synchronisation', () {
    test('le serveur remplace la liste locale', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState(await LocalStore.open(), _ServerApi([order('S1', '620000001', name: 'Serveur')]));
      s.session = const UserSession(phone: '651230000', name: 'S', role: Role.vendor, token: 't', siteId: 'taouyah');
      s.siteOrders = MockData.siteOrders();
      await s.refreshSiteOrders();
      expect(s.siteOrders.map((o) => o.ref), ['S1']);
      expect(s.store.readSiteOrders().single.ref, 'S1');
    });

    test('réseau en panne : la liste locale est gardée', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState(await LocalStore.open(), _BrokenApi());
      s.session = const UserSession(phone: '651230000', name: 'S', role: Role.vendor, token: 't', siteId: 'taouyah');
      s.siteOrders = MockData.siteOrders();
      final n = s.siteOrders.length;
      await s.refreshSiteOrders();
      expect(s.siteOrders, hasLength(n));
    });

    test('un client ou un livreur ne charge pas les commandes du site', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState(await LocalStore.open(), _ServerApi([order('S1', '620000001')]));
      s.session = const UserSession(phone: '622450000', name: 'C', role: Role.client, token: 't');
      await s.refreshSiteOrders();
      expect(s.siteOrders, isEmpty);
    });
  });

  group('clients du site', () {
    test('regroupe commandes et achats par numéro', () async {
      final s = await vendor();
      final clients = s.siteClients;
      // 4 numéros de commande + 2 numéros d'achats au comptoir, dont 2 en commun (Fatoumata, Moussa)
      final byPhone = {for (final c in clients) c.phone: c};
      expect(byPhone.keys, containsAll(['622450000', '664300118', '655908877', '628440102', '664120355']));
      final fatoumata = byPhone['628440102']!;
      expect(fatoumata.name, 'Fatoumata Barry');
      expect(fatoumata.orders, hasLength(1));
      expect(fatoumata.sales, hasLength(1), reason: 'sa commande et son achat au comptoir sont réunis');
      expect(fatoumata.purchases, 2);
      expect(fatoumata.spent, 143500 + 143500);
      expect(byPhone['622450000']!.openOrders, 1);
      expect(byPhone['622450000']!.spent, 0, reason: 'commande pas encore livrée');
    });

    test('la commande annulée ne compte pas dans les achats', () async {
      final s = await vendor();
      final moussa = s.siteClients.firstWhere((c) => c.phone == '664120355');
      expect(moussa.orders.single.status, OrderStatus.cancelled);
      expect(moussa.purchases, 1, reason: 'seulement l\'achat au comptoir');
      expect(moussa.spent, 72000);
    });

    test('numéro avec indicatif, espaces ou sans nom', () async {
      final s = await vendor(seed: false);
      s.siteOrders = [order('A', '+224 621 00 00 00', name: 'Awa Sylla')];
      s.sales = [
        Sale(
            id: 'x',
            bottleCode: 'BLU-12K-004999',
            format: BottleFormat.kg12,
            type: SaleType.exchange,
            payment: PaymentMethod.cash,
            amount: 143500,
            siteId: 'taouyah',
            vendorPhone: '651230000',
            customerPhone: '224621000000',
            scannedAt: DateTime.now()),
        Sale(
            id: 'y',
            bottleCode: 'BLU-12K-004998',
            format: BottleFormat.kg12,
            type: SaleType.exchange,
            payment: PaymentMethod.cash,
            amount: 143500,
            siteId: 'taouyah',
            vendorPhone: '651230000',
            customerPhone: '655111222',
            scannedAt: DateTime.now()),
        Sale(
            id: 'z',
            bottleCode: 'BLU-12K-004997',
            format: BottleFormat.kg12,
            type: SaleType.exchange,
            payment: PaymentMethod.cash,
            amount: 143500,
            siteId: 'taouyah',
            vendorPhone: '651230000',
            scannedAt: DateTime.now()),
      ];
      final clients = s.siteClients;
      expect(clients, hasLength(2), reason: 'une vente sans numéro ne crée pas de fiche');
      final awa = clients.firstWhere((c) => c.phone == '621000000');
      expect(awa.name, 'Awa Sylla');
      expect(awa.orders, hasLength(1));
      expect(awa.sales, hasLength(1));
      final anon = clients.firstWhere((c) => c.phone == '655111222');
      expect(anon.name, 'Client +224 655111222');
    });

    test('la vente garde le nom saisi', () async {
      final s = await vendor(seed: false);
      s.stock.fullSerials.add('BLU-12K-004812');
      final sale = await s.recordSale(
          bottleCode: 'BLU-12K-004812',
          type: SaleType.exchange,
          payment: PaymentMethod.cash,
          customerPhone: '620111222',
          customerName: '  Kadiatou Sylla ');
      expect(sale.customerName, 'Kadiatou Sylla');
      expect(Sale.fromJson(sale.toJson()).customerName, 'Kadiatou Sylla');
      expect(s.siteClients.single.name, 'Kadiatou Sylla');
      expect((s.queue.single.payload)['customerName'], 'Kadiatou Sylla', reason: 'envoyé au dashboard');
      final blank = await s.recordSale(
          bottleCode: 'BLU-12K-004790',
          type: SaleType.exchange,
          payment: PaymentMethod.cash,
          customerName: '   ');
      expect(blank.customerName, isNull);
    });
  });

  group('tickets', () {
    test('commande du site : bon de commande puis ticket de livraison', () {
      final orders = MockData.siteOrders();
      final open = TicketData.fromSiteOrder(orders.firstWhere((o) => o.ref == 'BLU-0412'), siteName: 'Relais Taouyah');
      expect(open.title, 'BON DE COMMANDE');
      expect(open.info, contains(('Site', 'Relais Taouyah')));
      expect(open.info, contains(('Tél.', '+224 622450000')));
      expect(open.note, contains('en route'));
      expect(open.totalText, gnf(143500, withUnit: true));

      final done = TicketData.fromSiteOrder(orders.firstWhere((o) => o.ref == 'BLU-0398'));
      expect(done.title, 'TICKET DE LIVRAISON');
      expect(done.note, isNull);
      expect(done.lines.any((l) => l.label.contains('12,5 kg')), isTrue, reason: 'poids constaté');

      final cancelled = TicketData.fromSiteOrder(orders.firstWhere((o) => o.status == OrderStatus.cancelled));
      expect(cancelled.noteIsAlert, isTrue);
      expect(cancelled.note, contains('ANNULÉE'));
    });

    test('vente : le nom du client apparaît sur le ticket', () {
      final s = MockData.vendorSalesSeed('taouyah', '651230000').first;
      final t = TicketData.fromSale(s, siteName: 'Relais Taouyah');
      expect(t.info, contains(('Client', 'Fatoumata Barry')));
      expect(t.info, contains(('Tél.', '+224 628440102')));
    });

    test('livraison : le vide scanné figure sur le ticket avant la clôture', () {
      final c = MockData.courses().first;
      final t = TicketData.fromCourse(c, emptyCode: 'BLU-12K-001234');
      expect(t.lines.any((l) => l.label.contains('BLU-12K-001234')), isTrue);
    });
  });

  group('écrans', () {
    testWidgets('liste des commandes : filtres, détail, ticket', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      await t.pumpWidget(host(s, const SiteOrdersScreen()));
      await t.pumpAndSettle();

      expect(find.text('Commandes'), findsOneWidget);
      expect(find.text('Aïssatou Bah'), findsOneWidget);
      expect(find.text('Restaurant Le Damier'), findsOneWidget);
      expect(find.text('Fatoumata Barry'), findsNothing, reason: 'livrée : onglet « Terminées »');

      await t.tap(find.text('Terminées 2'));
      await t.pumpAndSettle();
      expect(find.text('Fatoumata Barry'), findsOneWidget);
      expect(find.text('Moussa Camara'), findsOneWidget);
      expect(find.text('Aïssatou Bah'), findsNothing);

      await t.tap(find.text('Toutes'));
      await t.pumpAndSettle();
      expect(find.text('Aïssatou Bah'), findsOneWidget);
      expect(find.text('Moussa Camara'), findsOneWidget);

      await t.tap(find.text('Aïssatou Bah'));
      await t.pumpAndSettle();
      expect(find.byType(SiteOrderDetailScreen), findsOneWidget);
      expect(find.text('BLU-0412'), findsWidgets);
      expect(find.text('En route'), findsWidgets);
      expect(find.text('Mamadou Diallo'), findsOneWidget);
      expect(find.text('+224 622450000'), findsOneWidget);

      await t.scrollUntilVisible(find.text('Voir le bon de commande'), 200);
      await t.pumpAndSettle();
      await t.tap(find.text('Voir le bon de commande'));
      await t.pumpAndSettle();
      expect(find.byType(TicketScreen), findsOneWidget);
      expect(find.text('BON DE COMMANDE'), findsOneWidget);
    });

    testWidgets('détail d\'une commande annulée : pas de parcours', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      await t.pumpWidget(host(s, const SiteOrderDetailScreen(orderRef: 'BLU-0391')));
      await t.pumpAndSettle();
      expect(find.textContaining('a annulé cette commande'), findsOneWidget);
      expect(find.text('Livreur affecté'), findsNothing);
    });

    testWidgets('le détail suit le nouveau statut en direct', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      await t.pumpWidget(host(s, const SiteOrderDetailScreen(orderRef: 'BLU-0419')));
      await t.pumpAndSettle();
      expect(find.text('pas encore affecté'), findsOneWidget);
      s.onSiteOrderStatus(s.siteOrders.firstWhere((o) => o.ref == 'BLU-0419'), OrderStatus.assigned);
      await t.pumpAndSettle();
      expect(find.text('pas encore affecté'), findsNothing);
      expect(find.text('Mamadou Diallo'), findsOneWidget);
    });

    testWidgets('commande inconnue : message clair', (t) async {
      final s = await vendor();
      await t.pumpWidget(host(s, const SiteOrderDetailScreen(orderRef: 'BLU-9999')));
      await t.pumpAndSettle();
      expect(find.text('Cette commande n\'existe plus.'), findsOneWidget);
    });

    testWidgets('liste des clients : recherche et fiche', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      await t.pumpWidget(host(s, const ClientsScreen()));
      await t.pumpAndSettle();

      expect(find.text('Mes clients'), findsOneWidget);
      expect(find.text('Fatoumata Barry'), findsOneWidget);
      expect(find.text('Aïssatou Bah'), findsOneWidget);

      await t.enterText(find.byType(TextField), 'fatou');
      await t.pumpAndSettle();
      expect(find.text('Fatoumata Barry'), findsOneWidget);
      expect(find.text('Aïssatou Bah'), findsNothing);

      await t.enterText(find.byType(TextField), '6645');
      await t.pumpAndSettle();
      expect(find.text('Aucun client ne correspond.'), findsOneWidget);

      await t.enterText(find.byType(TextField), '628 44');
      await t.pumpAndSettle();
      expect(find.text('Fatoumata Barry'), findsOneWidget, reason: 'recherche par numéro');

      await t.tap(find.text('Fatoumata Barry'));
      await t.pumpAndSettle();
      expect(find.byType(ClientDetailScreen), findsOneWidget);
      expect(find.text('Fiche client'), findsOneWidget);
      expect(find.text('+224 628440102'), findsOneWidget);
      expect(find.text('Commandes'), findsOneWidget);
      expect(find.text('Achats au comptoir'), findsOneWidget);
      expect(find.text('BLU-12K-004601'), findsOneWidget);
    });

    testWidgets('filtre « commande en cours » et liste vide', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      await t.pumpWidget(host(s, const ClientsScreen()));
      await t.pumpAndSettle();
      await t.tap(find.text('Commande en cours 3'));
      await t.pumpAndSettle();
      expect(find.text('Aïssatou Bah'), findsOneWidget);
      expect(find.text('Fatoumata Barry'), findsNothing);

      final empty = await vendor(seed: false);
      await t.pumpWidget(host(empty, const ClientsScreen()));
      await t.pumpAndSettle();
      expect(find.textContaining('Pas encore de client'), findsOneWidget);
    });

    testWidgets('espace vendeur : les six onglets et leurs écrans', (t) async {
      await t.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor();
      // La police des tests, très large, fait déborder certaines cartes : on ignore ces faux débordements.
      final previous = FlutterError.onError;
      FlutterError.onError = (d) {
        if (d.toString().contains('overflowed')) return;
        previous?.call(d);
      };
      addTearDown(() => FlutterError.onError = previous);

      await t.pumpWidget(host(s, const VendorShell()));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Commandes à suivre'), findsOneWidget);
      expect(find.byIcon(Icons.local_shipping_outlined), findsWidgets);

      await t.tap(nav(Icons.local_shipping_outlined));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('En cours 3'), findsOneWidget);

      await t.tap(nav(Icons.people_outline));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Chercher un nom ou un numéro'), findsOneWidget);
      expect(find.text('Mes clients'), findsWidgets);

      await t.tap(nav(Icons.receipt_long_outlined));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Mes ventes'), findsOneWidget);

      await t.tap(nav(Icons.person_outline));
      await t.pump(const Duration(milliseconds: 400));
      expect(find.text('Mon compte'), findsOneWidget);
    });

    testWidgets('formulaire de vente : nom et numéro du client', (t) async {
      await t.binding.setSurfaceSize(const Size(390, 900));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = await vendor(seed: false);
      s.stock.fullSerials.add('BLU-12K-004812');
      await t.pumpWidget(host(s, const SaleFormScreen(bottleCode: 'BLU-12K-004812')));
      await t.pumpAndSettle();
      expect(find.text('Client (facultatif)'), findsOneWidget);
      expect(find.text('Nom du client'), findsOneWidget);
    });
  });
}
