import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/backend.dart';
import 'package:blue_energy/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

GasOrder order(PaymentMethod pay, {OrderStatus status = OrderStatus.received, bool paid = false}) => GasOrder(
      ref: 'BLU-0500',
      clientRef: 'order-abc',
      format: BottleFormat.kg12,
      address: 'Kipé',
      landmark: '',
      slot: '14h – 16h',
      payment: pay,
      createdAt: DateTime(2026, 12, 9),
      status: status,
      paid: paid,
    );

void main() {
  group('paiement en ligne', () {
    test('seuls Orange Money et MoMo non payés se paient en ligne', () {
      expect(order(PaymentMethod.orangeMoney).canPayOnline, isTrue);
      expect(order(PaymentMethod.momo).canPayOnline, isTrue);
      expect(order(PaymentMethod.cash).canPayOnline, isFalse);
      expect(order(PaymentMethod.momo, paid: true).canPayOnline, isFalse);
      expect(order(PaymentMethod.momo, status: OrderStatus.cancelled).canPayOnline, isFalse);
    });

    test("l'état payé survit à l'enregistrement sur le téléphone", () {
      final o = GasOrder.fromJson(order(PaymentMethod.momo, paid: true).toJson());
      expect(o.paid, isTrue);
    });

    test('my_orders marque la commande payée', () {
      final o = GasOrder.fromServer({
        'ref': 'BLU-0500', 'format': 'kg12', 'payment': 'orange_money', 'status': 'recue', 'paid': true,
        'created_at': '2026-12-09T10:00:00Z',
      });
      expect(o.paid, isTrue);
    });

    test("createPayment rend l'adresse de la page de paiement", () async {
      final b = FakeBackend({'create_payment': {'ok': true, 'url': 'https://chapchappay.com/pay/op-1'}});
      final url = await ApiClient(backend: b).createPayment('order-abc');
      expect(url, 'https://chapchappay.com/pay/op-1');
      expect(b.calls.single.$1, 'create_payment');
      expect(b.calls.single.$2, {'client_ref': 'order-abc'});
    });

    test('un refus du serveur devient un message lisible', () async {
      final b = FakeBackend({'create_payment': {'ok': false, 'message': 'Commande déjà payée'}});
      expect(ApiClient(backend: b).createPayment('order-abc'),
          throwsA(isA<ApiException>().having((e) => e.message, 'message', 'Commande déjà payée')));
      final denied = FakeBackend({'create_payment': BackendRefusal('Connexion requise')});
      expect(ApiClient(backend: denied).createPayment('x'), throwsA(isA<ApiException>()));
    });
  });
}
