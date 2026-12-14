import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/mock_data.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Map<String, dynamic> _row(String code, String name, {double? lat, double? lng}) => {
      'code': code,
      'name': name,
      'kind': 'relais',
      'address': 'Carrefour',
      'lat': lat,
      'lng': lng,
      'opens': '08:00',
      'closes': '19:00',
      'is_open': true,
      'full_6': 3,
      'full_12': 0,
    };

Future<AppState> _app(FakeBackend server) async {
  final s = AppState(await LocalStore.open(), ApiClient(backend: server));
  addTearDown(s.dispose);
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('vrai serveur : aucun point de démonstration, la liste est celle du serveur', () async {
    final server = FakeBackend({
      'public_sites': [_row('nouveau', 'Relais Nouveau', lat: 9.6, lng: -13.6), _row('kipe', 'Kipé 2')]
    });
    final app = await _app(server);
    expect(app.depots, isEmpty);
    await app.refreshSites();
    expect(app.depots.map((d) => d.name), ['Relais Nouveau', 'Kipé 2']);
    final d = app.depots.first;
    expect((d.isRelay, d.opens, d.stock6, d.stock12, d.latitude, d.distanceKm), (true, '8h', 3, 0, 9.6, null));
  });

  test('liste gardée sur le téléphone pour la prochaine ouverture', () async {
    final app = await _app(FakeBackend({'public_sites': [_row('a', 'A', lat: 9.6, lng: -13.6)]}));
    await app.refreshSites();
    final again = await _app(FakeBackend({'public_sites': Exception('réseau')}));
    await again.refreshSites();
    expect(again.depots.single.name, 'A');
    expect(again.depots.single.longitude, -13.6);
  });

  test('point supprimé au dashboard : il disparaît', () async {
    final replies = <String, dynamic>{'public_sites': [_row('a', 'A'), _row('b', 'B')]};
    final app = await _app(FakeBackend(replies));
    await app.refreshSites();
    replies['public_sites'] = [_row('b', 'B')];
    await app.refreshSites();
    expect(app.depots.map((d) => d.id), ['b']);
  });

  test('serveur pas encore migré : une ligne sans nom n\'est pas affichée', () {
    expect(Depot.fromServer({'code': 'x', 'opens': '07:00'}), isNull);
    expect(Depot.fromServer({'code': 'x', 'full_6': 9}, known: MockData.depots.first)!.stock6, 9);
  });

  test('sans liste, l\'espace vendeur garde un point de vente', () async {
    final app = await _app(FakeBackend());
    expect(app.site.id, app.siteId);
  });

  test('tri : les distances connues d\'abord, sinon par nom', () {
    final a = Depot.fromServer(_row('a', 'Zed'))!.withDistance(2);
    final b = Depot.fromServer(_row('b', 'Bravo'))!;
    final c = Depot.fromServer(_row('c', 'Alpha'))!;
    expect(([b, a, c]..sort(Depot.byDistance)).map((d) => d.id), ['a', 'c', 'b']);
  });
}
