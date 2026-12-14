import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/backend.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/features/client/report_screen.dart';
import 'package:blue_energy/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_backend.dart';
import 'server_test.dart' show action, server;

FakeBackend backend([Map<String, dynamic> extra = const {}]) =>
    FakeBackend({'current_customer_id': 'cust-1', ...extra});

PendingAction leak({String? ref}) =>
    action('complaint', {'type': 'fuite', 'description': 'Fuite ou odeur de gaz', 'ref': ref});

void main() {
  group('signalement', () {
    test('ajouté à complaints avec le client, la commande et l\'identifiant d\'envoi', () async {
      final b = backend()..rows['orders'] = [{'id': 'order-uuid'}];
      expect(await ApiClient(backend: b).push(leak(ref: 'BLU-0412')), isNull);
      final (table, row) = b.inserts.single;
      expect(table, 'complaints');
      expect(row['customer_id'], 'cust-1');
      expect(row['type'], 'fuite');
      expect(row['order_id'], 'order-uuid');
      expect(row['description'], '[complaint-1] Fuite ou odeur de gaz (commande BLU-0412)');
      expect(row['created_at'], endsWith('Z'));
    });

    test('un envoi répété ne crée pas de doublon', () async {
      final b = backend()..rows['complaints'] = [{'id': 'x'}];
      expect(await ApiClient(backend: b).push(leak()), isNull);
      expect(b.inserts, isEmpty);
    });

    test('refus définitif rendu, panne réseau à retenter', () async {
      final denied = ApiClient(backend: backend({'insert': BackendRefusal('Droits')}));
      expect(await denied.push(leak()), 'Droits');
      final down = ApiClient(backend: backend({'insert': Exception('réseau')}));
      await expectLater(down.push(leak()), throwsException);
      final unknown = FakeBackend();
      expect(await ApiClient(backend: unknown).push(leak()), isNotNull);
      expect(unknown.inserts, isEmpty);
    });

    test('hors ligne, une fuite passe devant les autres envois', () async {
      final s = await server(backend(), role: Role.client);
      s.setSimulateOffline(true);
      await s.reportProblem(type: 'retard', description: 'Retard important');
      await s.reportProblem(type: 'fuite', description: 'Fuite ou odeur de gaz');
      expect(s.queue.map((a) => a.payload['type']), ['fuite', 'retard']);
    });

    testWidgets('l\'écran met la fuite dans la file et ne promet rien hors ligne', (tester) async {
      // Large : la police de test est plus large que la vraie.
      tester.view.physicalSize = const Size(2400, 3600);
      addTearDown(tester.view.reset);
      final s = (await tester.runAsync(() => server(backend(), role: Role.client)))!;
      s.setSimulateOffline(true);
      await tester.pumpWidget(AppScope(state: s, child: const MaterialApp(home: ReportScreen())));
      await tester.tap(find.text('Fuite ou odeur de gaz'));
      await tester.pump();
      expect(find.textContaining('Appelez-nous sans attendre'), findsOneWidget);
      expect(find.textContaining('technicien est prévenu'), findsNothing);
      expect(find.byIcon(Icons.photo_camera_outlined), findsOneWidget);
      await tester.tap(find.text('Envoyer le signalement'));
      await tester.pumpAndSettle();
      expect(s.queue.single.type, 'complaint');
      expect(s.queue.single.payload['type'], 'fuite');
    });
  });
}
