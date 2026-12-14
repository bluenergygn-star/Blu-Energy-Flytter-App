import 'package:blue_energy/data/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';

/// Les fonctions du serveur `register_push_device(p_token, p_platform, …)` et
/// `unregister_push_device(p_token)` : l'application doit envoyer ces noms exacts.
void main() {
  test('enregistrement du téléphone : paramètres attendus par le serveur', () async {
    final b = FakeBackend();
    await ApiClient(backend: b).registerPushDevice('fid-123', 'android');
    expect(b.calls.single.$1, 'register_push_device');
    expect(b.calls.single.$2, {'p_token': 'fid-123', 'p_platform': 'android'});
  });

  test('retrait du téléphone : paramètre p_token', () async {
    final b = FakeBackend();
    await ApiClient(backend: b).unregisterPushDevice('fid-123');
    expect(b.calls.single.$1, 'unregister_push_device');
    expect(b.calls.single.$2, {'p_token': 'fid-123'});
  });

  test('mode démonstration : aucun appel serveur', () async {
    final api = ApiClient();
    await api.registerPushDevice('fid-123', 'ios');
    await api.unregisterPushDevice('fid-123');
  });
}
