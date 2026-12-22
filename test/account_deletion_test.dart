import 'package:blue_energy/common/profile_screen.dart';
import 'package:blue_energy/core/theme.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

Future<AppState> _pump(WidgetTester t, FakeBackend b) async {
  SharedPreferences.setMockInitialValues({});
  final state = AppState(await LocalStore.open(), ApiClient(backend: b));
  state.session = const UserSession(name: 'Awa Diallo', phone: '622000000', role: Role.client, token: 't');
  await t.pumpWidget(AppScope(
    state: state,
    child: MaterialApp(theme: buildTheme(), home: const ProfileScreen()),
  ));
  await t.scrollUntilVisible(find.text('Supprimer mon compte'), 200);
  await t.tap(find.text('Supprimer mon compte'));
  await t.pumpAndSettle();
  return state;
}

void main() {
  testWidgets('suppression : demande envoyée au service client puis déconnexion', (t) async {
    final b = FakeBackend({'chat_send': {'ok': true}});
    final state = await _pump(t, b);
    await t.tap(find.text('Envoyer la demande'));
    await t.pumpAndSettle();
    final sent = b.calls.firstWhere((c) => c.$1 == 'chat_send').$2!;
    expect(sent['p_key'], 'support');
    expect(sent['p_body'], contains('+224 622000000'));
    expect(state.session, isNull);
  });

  testWidgets('suppression : envoi refusé, le compte reste connecté', (t) async {
    final b = FakeBackend({'chat_send': Exception('réseau')});
    final state = await _pump(t, b);
    await t.tap(find.text('Envoyer la demande'));
    await t.pumpAndSettle();
    expect(state.session, isNotNull);
    expect(find.textContaining('Demande non envoyée'), findsOneWidget);
  });
}
