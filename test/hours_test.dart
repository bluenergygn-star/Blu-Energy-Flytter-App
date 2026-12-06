import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/mock_data.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/vendor/hours_screen.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

DateTime at(int h, [int m = 0]) => DateTime(2026, 12, 8, h, m);

Future<AppState> vendorApp() async {
  SharedPreferences.setMockInitialValues({});
  final app = AppState(await LocalStore.open(), ApiClient());
  app.session = const UserSession(
      phone: '651230000', name: 'Saran Keïta', role: Role.vendor, token: 'demo', siteId: 'taouyah');
  app.simulateOffline = true; // pas d'envoi pendant le test : on regarde la file
  return app;
}

void main() {
  const kipe = Depot(
      id: 'k', name: 'K', isRelay: false, address: '', distanceKm: 1, stock6: 1, stock12: 1,
      opensMin: 7 * 60, closesMin: 20 * 60, mapX: 0, mapY: 0);

  group('statut selon les heures', () {
    test('ouvert dans les heures, fermé avant et après, la fermeture est exclusive', () {
      expect(kipe.isOpenAt(at(6, 59)), isFalse);
      expect(kipe.isOpenAt(at(7)), isTrue);
      expect(kipe.isOpenAt(at(13, 30)), isTrue);
      expect(kipe.isOpenAt(at(19, 59)), isTrue);
      expect(kipe.isOpenAt(at(20)), isFalse);
      expect(kipe.isOpenAt(at(23, 30)), isFalse);
    });

    test('fermeture après minuit', () {
      final night = kipe.copyWith(opensMin: 18 * 60, closesMin: 2 * 60);
      expect(night.isOpenAt(at(17, 59)), isFalse);
      expect(night.isOpenAt(at(18)), isTrue);
      expect(night.isOpenAt(at(1, 30)), isTrue);
      expect(night.isOpenAt(at(2)), isFalse);
    });

    test('une fermeture décidée par blue energy l\'emporte sur les heures', () {
      expect(kipe.copyWith(forceClosed: true).isOpenAt(at(12)), isFalse);
    });

    test('libellés et format du serveur', () {
      expect(Depot.hourLabel(7 * 60), '7h');
      expect(Depot.hourLabel(20 * 60 + 30), '20h30');
      expect(Depot.clock(7 * 60 + 5), '07:05');
      expect(Depot.parseClock('07:00:00'), 420);
      expect(Depot.parseClock('20:30'), 1230);
      expect(Depot.parseClock('25:00'), isNull);
      expect(Depot.parseClock(null), isNull);
      expect(kipe.opens, '7h');
      expect(kipe.closes, '20h');
    });

    test('les dépôts de démonstration ont des horaires, Nongo est fermé par blue energy', () {
      expect(MockData.depots.every((d) => d.opensMin < d.closesMin), isTrue);
      expect(MockData.depots.firstWhere((d) => d.id == 'nongo').forceClosed, isTrue);
    });
  });

  group('le vendeur règle ses heures', () {
    test('le point de vente suit les nouvelles heures, elles sont gardées et envoyées', () async {
      final app = await vendorApp();
      expect(app.site.opens, '7h');
      expect(await app.setSiteHours(8 * 60 + 30, 18 * 60), isTrue);
      expect(app.site.opensMin, 510);
      expect(app.site.closes, '18h');
      expect(app.site.isOpenAt(at(8)), isFalse);
      expect(app.site.isOpenAt(at(9)), isTrue);
      expect(app.site.isOpenAt(at(18)), isFalse);
      // les autres points ne bougent pas
      expect(app.depots.firstWhere((d) => d.id == 'kipe').closes, '20h');
      // gardé sur le téléphone
      expect(app.store.readSiteHours()['taouyah'], [510, 1080]);
      // envoyé au dashboard avec le format du serveur
      final a = app.queue.single;
      expect(a.type, 'hours');
      expect(a.payload, {'site': 'taouyah', 'open': '08:30', 'close': '18:00'});
    });

    test('heures identiques refusées, rien n\'est envoyé', () async {
      final app = await vendorApp();
      expect(await app.setSiteHours(600, 600), isFalse);
      expect(app.queue, isEmpty);
      expect(app.site.opensMin, 420);
    });

    test('les heures gardées sont reprises au démarrage', () async {
      final app = await vendorApp();
      await app.setSiteHours(6 * 60, 22 * 60);
      final again = AppState(app.store, ApiClient());
      again.applyStoredHours();
      expect(again.depots.firstWhere((d) => d.id == 'taouyah').closes, '22h');
      again.dispose();
    });
  });

  group('écran des horaires', () {
    testWidgets('statut selon les heures, enregistrer seulement après un changement', (t) async {
      final app = await vendorApp();
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(AppScope(state: app, child: const MaterialApp(home: HoursScreen())));
      await t.pump();

      expect(find.text('Horaires d\'ouverture'), findsOneWidget);
      expect(find.text('7h'), findsOneWidget);
      expect(find.text('21h'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Enregistrer les horaires');
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      expect(t.takeException(), isNull);
    });

    test('libellé de statut', () {
      expect(openLabel(MockData.depots[0].copyWith(opensMin: 0, closesMin: 24 * 60 - 1)), 'Ouvert · ferme à 23h59');
      expect(openLabel(MockData.depots[0].copyWith(forceClosed: true)), 'Fermé par blue energy');
      final closed = MockData.depots[0].copyWith(opensMin: 7 * 60, closesMin: 7 * 60 + 1);
      // fermé à tout autre moment que 7h00 : le libellé annonce la prochaine ouverture
      if (!closed.open) expect(openLabel(closed), 'Fermé · ouvre à 7h');
    });
  });
}
