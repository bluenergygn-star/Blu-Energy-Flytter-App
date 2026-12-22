import 'package:blue_energy/core/theme.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/auth/sign_up_screen.dart';
import 'package:blue_energy/features/client/rating_sheet.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Future<AppState> _pump(WidgetTester t, FakeBackend b, WidgetBuilder open) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(await LocalStore.open(), ApiClient(backend: b));
  await t.binding.setSurfaceSize(const Size(360, 640));
  await t.pumpWidget(AppScope(
    state: state,
    child: MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(builder: open)),
            child: const Text('ouvrir'),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.text('ouvrir'));
  await t.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('inscription : numéro invalide refusé, numéro connu expliqué, retour = déconnexion', (t) async {
    final b = FakeBackend({
      'create_client_profile': {'ok': false, 'code': 'phone_known', 'message': 'Numéro déjà connu'}
    });
    await _pump(t, b, (_) => const SignUpScreen());

    await t.enterText(find.byKey(const Key('signUpName')), 'Awa Diallo');
    await t.enterText(find.byKey(const Key('signUpPhone')), '12345');
    await t.tap(find.text('Continuer'));
    await t.pump();
    expect(b.calls, isEmpty);

    await t.enterText(find.byKey(const Key('signUpPhone')), '+224 622 00 00 00');
    await t.tap(find.text('Continuer'));
    await t.pumpAndSettle();
    expect(b.calls.single.$2, {'p_full_name': 'Awa Diallo', 'p_phone': '622000000'});
    expect(find.text('Numéro déjà connu'), findsOneWidget);
    expect(b.signedIn, isTrue);

    await t.pageBack();
    await t.pumpAndSettle();
    expect(b.signedIn, isFalse);
    expect(t.takeException(), isNull);
  });

  testWidgets('note : envoi impossible sans étoile, puis enregistré', (t) async {
    final order = GasOrder.fromServer({
      'ref': 'BLU-0403',
      'status': 'livree',
      'created_at': '2026-12-09T10:00:00Z',
      'client_rating': null,
    });
    final b = FakeBackend({'rate_order': {'ok': true}});
    await _pump(t, b, (_) => Scaffold(body: RatingSheet(order: order)));

    await t.tap(find.text('Envoyer'));
    await t.pump();
    expect(b.calls, isEmpty);

    await t.tap(find.byKey(const Key('star4')));
    await t.enterText(find.byType(TextField), 'Rapide');
    await t.tap(find.text('Envoyer'));
    await t.pumpAndSettle();
    expect(b.calls.single.$2, {'p_ref': 'BLU-0403', 'p_rating': 4, 'p_comment': 'Rapide'});
    expect(order.rating, 4);
    expect(t.takeException(), isNull);
  });
}
