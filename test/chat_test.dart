import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/backend.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

/// Discussion : les fonctions `chat_messages(p_key)` et `chat_send(p_key, p_body, p_client_id)`.
void main() {
  test('lecture : messages du serveur, les miens à droite', () async {
    final b = FakeBackend({
      'chat_messages': [
        {'id': 1, 'body': 'Bonjour', 'author': 'Fatou', 'mine': false, 'created_at': '2026-12-14T10:05:00Z'},
        {'id': 2, 'body': 'Merci', 'author': 'Aïssatou', 'mine': true, 'created_at': '2026-12-14T10:06:00Z'},
      ],
    });
    final list = await ApiClient(backend: b).fetchChat('order:BLU-0412');
    expect(b.calls.single.$1, 'chat_messages');
    expect(b.calls.single.$2, {'p_key': 'order:BLU-0412'});
    expect(list!.map((m) => m.text), ['Bonjour', 'Merci']);
    expect(list.map((m) => m.mine), [false, true]);
    expect(list[0].author, 'Fatou');
    expect(list[1].author, isNull);
  });

  test('envoi : paramètres attendus par le serveur', () async {
    final b = FakeBackend({'chat_send': {'ok': true}});
    await ApiClient(backend: b).sendChat('support', 'Salut', 'c-1');
    expect(b.calls.single.$1, 'chat_send');
    expect(b.calls.single.$2, {'p_key': 'support', 'p_body': 'Salut', 'p_client_id': 'c-1'});
  });

  test('envoi refusé : message d\'erreur lisible', () async {
    final b = FakeBackend({'chat_send': BackendRefusal('Discussion introuvable')});
    expect(ApiClient(backend: b).sendChat('order:X', 'a', 'c-2'),
        throwsA(isA<ApiException>()));
  });

  test('démonstration : discussion locale, aucun appel serveur', () async {
    final api = ApiClient();
    expect(await api.fetchChat('support'), isNull);
    await api.sendChat('support', 'Salut', 'c-3');
  });
}
