import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/backend.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/data/workspace.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

PendingAction _complaint(String type) => PendingAction(
      id: 'c1',
      type: 'complaint',
      payload: {'type': type, 'description': 'Collerette', 'ref': null, 'photo': 'aGVsbG8='},
      createdAt: DateTime(2026, 12, 15),
    );

void main() {
  test('commande avec position : le point GPS est envoyé après la commande', () async {
    final server = FakeBackend({
      'app_sync': {'ok': true, 'ref': 'BLU-0500'}
    });
    await ApiClient(backend: server).push(PendingAction(
        id: 'order-1', type: 'order', payload: {'lat': 9.6, 'lng': -13.6}, createdAt: DateTime(2026, 12, 15)));
    expect(server.calls.map((c) => c.$1), ['app_sync', 'set_order_location']);
    expect(server.calls.last.$2, {'p_client_ref': 'order-1', 'p_lat': 9.6, 'p_lng': -13.6});
  });

  test('serveur sans la fonction GPS : la commande est quand même acceptée', () async {
    final server = FakeBackend({
      'app_sync': {'ok': true, 'ref': 'BLU-0500'},
      'set_order_location': Exception('PGRST202 function not found'),
    });
    final refusal = await ApiClient(backend: server).push(PendingAction(
        id: 'order-1', type: 'order', payload: {'lat': 9.6, 'lng': -13.6}, createdAt: DateTime(2026, 12, 15)));
    expect(refusal, isNull);
  });

  test('photo déposée puis jointe au signalement', () async {
    final server = FakeBackend({'current_customer_id': 'cust'});
    await ApiClient(backend: server).push(_complaint('collerette'));
    expect(server.uploads, [('complaint-photos', 'c1.jpg')]);
    expect(server.inserts.single.$2['photo_url'], 'compte/c1.jpg');
  });

  test('photo refusée : le signalement part sans elle', () async {
    final server = FakeBackend({'current_customer_id': 'cust', 'upload': BackendRefusal('bucket')});
    final action = _complaint('collerette');
    await ApiClient(backend: server).push(action);
    expect(server.inserts.single.$2.containsKey('photo_url'), isFalse);
    expect(action.payload['photoSkipped'], isTrue);
  });

  test('réseau coupé pendant la photo : on réessaie, sauf pour une fuite', () async {
    final server = FakeBackend({'current_customer_id': 'cust', 'upload': Exception('réseau')});
    final api = ApiClient(backend: server);
    await expectLater(api.push(_complaint('collerette')), throwsException);
    expect(server.inserts, isEmpty);
    await api.push(_complaint('fuite'));
    expect(server.inserts, hasLength(1));
  });

  test('prix du serveur appliqués', () {
    final refill = BottleFormat.kg12.price, deposit = BottleFormat.kg12.deposit;
    final joint = equipmentCatalog.last;
    addTearDown(() {
      applyServerPrices([
        {'format': 'kg12', 'refill_price': refill, 'deposit': deposit}
      ]);
      applyEquipmentPrices([
        {'code': joint.code, 'price': joint.defaultPrice}
      ]);
    });
    applyServerPrices([
      {'format': 'kg12', 'refill_price': 150000, 'deposit': 260000}
    ]);
    applyEquipmentPrices([
      {'code': joint.code, 'price': 6000}
    ]);
    expect(BottleFormat.kg12.price, 150000);
    expect(BottleFormat.kg12.deposit, 260000);
    expect(joint.price, 6000);
  });

  test('bouteille du client lue depuis le serveur', () {
    final b = Bottle.fromServer({
      'serial': 'BLU-06K-000007',
      'format': 'kg6',
      'requalified_on': '2024-03-10',
      'next_requalification': null,
      'last_weight': 6,
      'last_weighed_at': null,
    })!;
    expect(b.format, BottleFormat.kg6);
    expect(b.requalified, '03/2024');
    expect(b.nextRequalification, isEmpty);
    expect(b.lastWeight, 6.0);
    expect(Bottle.fromServer(null), isNull);
  });

  test('courses : point GPS joint à la bonne course', () {
    final courses = coursesFromWorkspace({
      'courses': [
        {'ref': 'A', 'status': 'affectee'},
        {'ref': 'B', 'status': 'affectee'},
      ],
      'locations': [
        {'ref': 'B', 'lat': 9.6, 'lng': -13.6}
      ],
    });
    expect(courses.first.lat, isNull);
    expect(courses.last.lat, 9.6);
  });
}
