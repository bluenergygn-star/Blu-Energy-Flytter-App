import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/app.dart';
import 'package:blue_energy/common/notifications_screen.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';

import 'fake_backend.dart';

/// État de l'application avec un compte connecté. `init()` n'est pas appelé :
/// il démarre des minuteurs et le plugin réseau, inutiles ici.
Future<AppState> boot(Role role, {ApiClient? api, Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final s = AppState(await LocalStore.open(), api ?? ApiClient());
  s.session = UserSession(
    phone: switch (role) { Role.client => '622450000', Role.driver => '661170000', Role.vendor => '651230000' },
    name: 'Test',
    role: role,
    token: 'demo',
    siteId: role == Role.vendor ? 'taouyah' : null,
  );
  s.onboardingDone = true;
  return s;
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 700));

List<NotifKind> kinds(AppState s) => s.notifications.reversed.map((n) => n.kind).toList();

Future<GasOrder> order(AppState s) => s.placeOrder(
      format: BottleFormat.kg12,
      address: 'Kipé',
      landmark: 'Pharmacie',
      slot: '14h – 16h',
      payment: PaymentMethod.cash,
    );

class _RefusingApi extends ApiClient {
  @override
  Future<String?> push(PendingAction action) async => 'Bouteille bloquée : poids contesté';
}

class _ServerApi extends ApiClient {
  _ServerApi(this.rows) : super(backend: FakeBackend());
  final List<Map<String, dynamic>> rows;
  int calls = 0;
  String? lastSince;

  @override
  Future<List<AppNotification>> fetchNotifications({String? since}) async {
    calls++;
    lastSince = since;
    return rows.map(AppNotification.fromServer).toList();
  }

  @override
  Future<void> markNotificationsRead(List<String> ids) async {}
}

void main() {
  group('client', () {
    test('commande : confirmée, puis chaque étape jusqu\'à la clôture', () async {
      final s = await boot(Role.client);
      final shown = <NotifKind>[];
      s.notificationStream.listen((n) => shown.add(n.kind));

      final o = await order(s);
      await settle();
      expect(kinds(s), [NotifKind.orderConfirmed]);
      expect(s.unreadCount, 1);

      for (var i = 0; i < 4; i++) {
        s.advanceOrderDemo(o);
      }
      await Future<void>.delayed(Duration.zero); // le flux livre ses événements en différé
      expect(o.status, OrderStatus.delivered);
      expect(kinds(s), [
        NotifKind.orderConfirmed,
        NotifKind.orderAssigned,
        NotifKind.orderPrepared,
        NotifKind.orderOnTheWay,
        NotifKind.orderDelivered,
      ]);

      await s.confirmDelivery(o);
      await Future<void>.delayed(Duration.zero);
      expect(s.notifications.first.kind, NotifKind.orderClosed);
      expect(s.notifications.first.read, isTrue, reason: 'action du client : simple trace');
      expect(shown, isNot(contains(NotifKind.orderClosed)), reason: 'pas de bannière pour sa propre action');
      expect(shown, contains(NotifKind.orderOnTheWay));
    });

    test('annulation : permise avant la préparation, refusée ensuite', () async {
      final s = await boot(Role.client);
      final o = await order(s);
      await settle();
      expect(o.status.cancellable, isTrue);

      await s.cancelOrder(o);
      expect(o.status, OrderStatus.cancelled);
      expect(s.activeOrder, isNull);
      expect(s.notifications.first.kind, NotifKind.orderCancelled);
      expect(s.queue.map((a) => a.type), ['cancel']);
      await settle();
      expect(s.queue, isEmpty);

      final o2 = await order(s);
      await settle();
      s.advanceOrderDemo(o2); // affectée : encore annulable
      expect(o2.status.cancellable, isTrue);
      s.advanceOrderDemo(o2); // préparée
      expect(o2.status.cancellable, isFalse);
      final before = s.notifications.length;
      await s.cancelOrder(o2);
      expect(o2.status, OrderStatus.prepared);
      expect(s.notifications.length, before);
    });

    test('hors ligne : commande gardée sur le téléphone, annulation sans rien envoyer', () async {
      final s = await boot(Role.client);
      s.setSimulateOffline(true);
      final o = await order(s);
      expect(s.notifications.first.kind, NotifKind.orderQueued);
      expect(s.notifications.first.read, isFalse);
      expect(s.queue.map((a) => a.type), ['order']);

      await s.cancelOrder(o);
      expect(s.queue, isEmpty, reason: 'la commande n\'est jamais partie : rien à annuler côté serveur');
      expect(o.status, OrderStatus.cancelled);

      s.setSimulateOffline(false);
      await settle();
      expect(s.queue, isEmpty);
    });

    test('hors ligne puis retour du réseau : envois synchronisés', () async {
      final s = await boot(Role.client);
      s.setSimulateOffline(true);
      await order(s);
      s.setSimulateOffline(false);
      await settle();
      final k = kinds(s);
      expect(k, containsAll([NotifKind.orderQueued, NotifKind.orderConfirmed, NotifKind.syncDone]));
      expect(k.last, NotifKind.syncDone);
    });
  });

  group('livreur', () {
    test('course clôturée ou renvoyée : trace silencieuse', () async {
      final s = await boot(Role.driver);
      final shown = <NotifKind>[];
      s.notificationStream.listen((n) => shown.add(n.kind));
      s.failCourse(s.courses[1], 'Client absent');
      await s.closeCourse(s.courses[0]);
      expect(kinds(s), [NotifKind.courseFailed, NotifKind.courseDone]);
      expect(s.unreadCount, 0);
      await Future<void>.delayed(Duration.zero);
      expect(shown, isEmpty);
    });

    test('événements du dispatch : nouvelle course, course annulée, message', () async {
      final s = await boot(Role.driver);
      final before = s.courses.length;
      s.simulateEvent();
      expect(s.courses.length, before + 1);
      expect(s.notifications.first.kind, NotifKind.courseAssigned);
      s.simulateEvent();
      expect(s.notifications.first.kind, NotifKind.courseCancelled);
      s.simulateEvent();
      expect(s.notifications.first.kind, NotifKind.message);
      expect(s.unreadCount, 3);
    });
  });

  group('vendeur', () {
    test('stock bas : prévenu une seule fois, au passage du seuil', () async {
      final s = await boot(Role.vendor);
      // 6 kg : seuil 5 → on amène le stock pile au seuil
      s.stock.addFull(BottleFormat.kg6, s.stock.threshold6 - s.stock.full6);
      expect(s.stock.low(BottleFormat.kg6), isFalse);

      await s.recordSale(
          bottleCode: 'BLU-06K-001370', type: SaleType.exchange, payment: PaymentMethod.cash);
      expect(s.notifications.map((n) => n.kind), [NotifKind.lowStock]);
      expect(s.notifications.first.title, contains('6 kg'));

      await s.recordSale(
          bottleCode: 'BLU-06K-001371', type: SaleType.exchange, payment: PaymentMethod.cash);
      expect(s.notifications.where((n) => n.kind == NotifKind.lowStock).length, 1);
      await settle();
    });

    test('vente acceptée : trace silencieuse', () async {
      final s = await boot(Role.vendor);
      await s.recordSale(
          bottleCode: 'BLU-12K-004812', type: SaleType.exchange, payment: PaymentMethod.cash);
      await settle();
      expect(s.notifications.first.kind, NotifKind.saleDone);
      expect(s.notifications.first.read, isTrue);
    });

    test('vente refusée par le dashboard : notification non lue avec le motif', () async {
      final s = await boot(Role.vendor, api: _RefusingApi());
      final shown = <NotifKind>[];
      s.notificationStream.listen((n) => shown.add(n.kind));
      await s.recordSale(
          bottleCode: 'BLU-12K-004812', type: SaleType.exchange, payment: PaymentMethod.cash);
      await settle();
      final n = s.notifications.first;
      expect(n.kind, NotifKind.saleRejected);
      expect(n.read, isFalse);
      expect(n.body, contains('Bouteille bloquée'));
      expect(shown, [NotifKind.saleRejected]);
    });

    test('demande, signalement, clôture du jour : traces silencieuses', () async {
      final s = await boot(Role.vendor);
      await s.requestRestock(BottleFormat.kg12, 20);
      await s.reportEquipment(s.equipment.firstWhere((e) => e.kind == EquipmentKind.fixed), 'écart');
      await s.closeDay();
      await settle();
      expect(kinds(s), containsAllInOrder([
        NotifKind.restockRequested,
        NotifKind.equipmentReported,
        NotifKind.dayClosed,
      ]));
      expect(s.unreadCount, 0);
    });

    test('événements du dashboard : réassort, vente refusée, écart de stock', () async {
      final s = await boot(Role.vendor);
      s.simulateEvent();
      s.simulateEvent();
      s.simulateEvent();
      expect(kinds(s), [NotifKind.restockOnTheWay, NotifKind.saleRejected, NotifKind.stockGap]);
      expect(s.unreadCount, 3);
    });
  });

  group('centre de notifications', () {
    test('lire, supprimer, tout effacer', () async {
      final s = await boot(Role.driver);
      s.simulateEvent();
      s.simulateEvent();
      expect(s.unreadCount, 2);
      s.markRead(s.notifications.first);
      expect(s.unreadCount, 1);
      s.markAllRead();
      expect(s.unreadCount, 0);
      s.removeNotification(s.notifications.first);
      expect(s.notifications.length, 1);
      s.clearNotifications();
      expect(s.notifications, isEmpty);
    });

    test('conservées après redémarrage, séparées par compte', () async {
      final s = await boot(Role.driver);
      s.simulateEvent();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final again = AppState(s.store, ApiClient());
      expect(again.store.readNotifications('661170000').length, 1);
      expect(again.store.readNotifications('622450000'), isEmpty);
    });

    test('bienvenue à la première connexion seulement', () async {
      SharedPreferences.setMockInitialValues({});
      final s = AppState(await LocalStore.open(), ApiClient());
      await s.verifyOtp('622450000', '4827');
      expect(kinds(s), [NotifKind.info]);
      expect(s.unreadCount, 1);
      await s.logout();
      expect(s.notifications, isEmpty, reason: 'rien ne reste affiché après la déconnexion');
      await s.verifyOtp('622450000', '4827');
      expect(s.notifications.length, 1, reason: 'liste retrouvée, pas de seconde bienvenue');
    });

    test('le serveur : reçues, sans doublon, avec curseur', () async {
      final api = _ServerApi([
        {'id': 7, 'kind': 'courseAssigned', 'title': 'Nouvelle course', 'body': 'BLU-0430', 'ref': 'BLU-0430',
         'created_at': '2026-12-06T10:00:00Z', 'read_at': null},
        {'id': 6, 'kind': 'inconnu', 'title': 'Autre', 'body': null, 'ref': null,
         'created_at': '2026-12-06T09:00:00Z', 'read_at': '2026-12-06T09:05:00Z'},
      ]);
      final s = await boot(Role.driver, api: api);
      await s.pullNotifications();
      expect(s.notifications.map((n) => n.id), ['srv-7', 'srv-6']);
      expect(s.notifications.first.kind, NotifKind.courseAssigned);
      expect(s.notifications.last.kind, NotifKind.info, reason: 'nature inconnue : affichée comme information');
      expect(s.unreadCount, 1);

      await s.pullNotifications();
      expect(s.notifications.length, 2, reason: 'pas de doublon');
      expect(api.lastSince, isNotNull, reason: 'seules les nouvelles sont demandées');
    });
  });

  testWidgets('bannière, cloche avec pastille et centre de notifications', (t) async {
    // La police des tests, très large, fait déborder les cartes de dépôts (ancien écran) : on les ignore.
    final previous = FlutterError.onError;
    FlutterError.onError = (d) {
      if (d.toString().contains('depots_screen.dart')) return;
      previous?.call(d);
    };
    addTearDown(() => FlutterError.onError = previous);

    final s = await boot(Role.client);
    await t.binding.setSurfaceSize(const Size(390, 844));
    await t.pumpWidget(AppScope(state: s, child: const BlueEnergyApp()));
    await t.pump(const Duration(seconds: 4)); // écran de départ
    await t.pump(const Duration(seconds: 1));

    expect(find.byIcon(Icons.notifications_none), findsOneWidget);
    s.notify(NotifKind.orderAssigned, 'Livreur affecté', 'Mamadou va préparer votre commande BLU-0430.');
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));

    expect(find.text('Livreur affecté'), findsOneWidget, reason: 'bannière');
    expect(find.text('1'), findsOneWidget, reason: 'pastille de la cloche');

    await t.tap(find.text('Livreur affecté'));
    await t.pumpAndSettle();
    expect(find.text('Notifications'), findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(NotificationsScreen),
            matching: find.text('Mamadou va préparer votre commande BLU-0430.')),
        findsOneWidget);
    expect(s.unreadCount, 0, reason: 'ouverte depuis la bannière : lue');

    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 6));
  });

  test('libellés de date', () {
    final now = DateTime(2026, 12, 6, 15, 0);
    expect(notifTime(DateTime(2026, 12, 6, 14, 59, 40), now), 'À l\'instant');
    expect(notifTime(DateTime(2026, 12, 6, 14, 30), now), 'Il y a 30 min');
    expect(notifTime(DateTime(2026, 12, 6, 9, 5), now), 'Aujourd\'hui · 09:05');
    expect(notifTime(DateTime(2026, 12, 5, 18, 0), now), 'Hier · 18:00');
    expect(notifTime(DateTime(2026, 12, 1, 8, 0), now), '1 déc. · 08:00');
  });
}
