import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:blue_energy/common/ticket_pdf.dart';
import 'package:blue_energy/core/format.dart';
import 'package:blue_energy/common/ticket_screen.dart';
import 'package:blue_energy/data/api_client.dart';
import 'package:blue_energy/data/local_store.dart';
import 'package:blue_energy/data/models.dart';
import 'package:blue_energy/data/ticket.dart';
import 'package:blue_energy/features/vendor/vendor_home_screen.dart';
import 'package:blue_energy/state/app_state.dart';

Sale sale({SaleType type = SaleType.exchange, SyncStatus sync = SyncStatus.synced, String? reason}) => Sale(
      id: 'sale-1',
      bottleCode: 'BLU-12K-004587',
      format: BottleFormat.kg12,
      type: type,
      payment: PaymentMethod.orangeMoney,
      amount: type == SaleType.exchange ? 143500 : 393500,
      siteId: 'taouyah',
      vendorPhone: '651230000',
      scannedAt: DateTime(2026, 12, 6, 14, 32),
      emptyReturned: 'BLU-12K-002210',
      customerPhone: '621000000',
      sync: sync,
      rejectReason: reason,
    );

void main() {
  group('contenu du ticket', () {
    test('vente par échange', () {
      final t = TicketData.fromSale(sale(), siteName: 'Relais Taouyah', vendorName: 'Saran Keïta');
      expect(t.title, 'TICKET DE VENTE');
      expect(t.total, 143500);
      expect(t.totalText, gnf(143500, withUnit: true));
      expect(t.lines.where((l) => l.price != null).map((l) => l.label), ['Recharge 12,5 kg']);
      expect(t.lines.map((l) => l.label), contains('Vide repris BLU-12K-002210'));
      expect(t.info, contains(('Vendeur', 'Saran Keïta')));
      expect(t.info, contains(('Date', '06/12/2026 14:32')));
      expect(t.note, isNull);
      expect(t.number, startsWith('V2612061432'));
    });

    test('première bouteille : la consigne est une ligne à part', () {
      final t = TicketData.fromSale(sale(type: SaleType.firstBottle), siteName: 'Relais Taouyah');
      final priced = t.lines.where((l) => l.price != null).toList();
      expect(priced.map((l) => l.label), ['Gaz 12,5 kg', 'Consigne bouteille']);
      expect(priced.map((l) => l.price), [gnf(143500), gnf(250000)]);
      expect(t.total, 393500);
    });

    test('le numéro reste le même d\'une ouverture à l\'autre', () {
      final a = TicketData.fromSale(sale(), siteName: 'X').number;
      final b = TicketData.fromSale(sale(), siteName: 'Y').number;
      expect(a, b);
    });

    test('vente refusée ou en attente : mention sur le ticket', () {
      final r = TicketData.fromSale(sale(sync: SyncStatus.rejected, reason: 'Bouteille bloquée'), siteName: 'X');
      expect(r.note, 'VENTE REFUSÉE : Bouteille bloquée');
      expect(r.noteIsAlert, isTrue);
      final p = TicketData.fromSale(sale(sync: SyncStatus.pending), siteName: 'X');
      expect(p.note, contains('En attente'));
      expect(p.noteIsAlert, isFalse);
    });

    test('commande : bon de commande puis ticket de livraison', () {
      final o = GasOrder(
        ref: 'BLU-0430',
        format: BottleFormat.kg6,
        address: 'Kipé',
        landmark: 'Pharmacie Aïcha',
        slot: '14h – 16h',
        payment: PaymentMethod.cash,
        createdAt: DateTime(2026, 12, 6, 9, 5),
      );
      var t = TicketData.fromOrder(o, clientName: 'Aïssatou Bah');
      expect(t.title, 'BON DE COMMANDE');
      expect(t.number, 'BLU-0430');
      expect(t.note, contains('à payer à la livraison'));

      o.status = OrderStatus.delivered;
      o.bottleCode = 'BLU-06K-001377';
      o.weighed = 6.0;
      o.driverName = 'Mamadou Diallo';
      t = TicketData.fromOrder(o);
      expect(t.title, 'TICKET DE LIVRAISON');
      expect(t.note, isNull);
      expect(t.lines.map((l) => l.label), containsAll(['Bouteille BLU-06K-001377', 'Poids constaté 6 kg']));
      expect(t.total, 72000);

      o.status = OrderStatus.cancelled;
      t = TicketData.fromOrder(o);
      expect(t.noteIsAlert, isTrue);
      expect(t.note, contains('ANNULÉE'));
    });

    test('course du livreur', () {
      final c = Course(
        ref: 'BLU-0412',
        clientName: 'Aïssatou Bah',
        clientSince: '8 mois',
        clientOrders: 11,
        area: 'Kipé',
        landmark: 'Portail vert',
        note: '',
        format: BottleFormat.kg12,
        slot: '14h – 16h',
        payment: PaymentMethod.orangeMoney,
        status: 'done',
        bottleCode: 'BLU-12K-004587',
        weight: 12.5,
        returnedEmpty: 'BLU-12K-002210',
        receiptSent: true,
      )..closedAt = DateTime(2026, 12, 6, 15, 10);
      final t = TicketData.fromCourse(c, driverName: 'Mamadou Diallo');
      expect(t.number, 'BLU-0412');
      expect(t.info, contains(('Date', '06/12/2026 15:10')));
      expect(t.lines.map((l) => l.label), containsAll(['Poids constaté 12,5 kg', 'Vide repris BLU-12K-002210']));
      expect(t.note, 'Reçu envoyé par WhatsApp');
    });
  });

  group('code-barres', () {
    test('le code-barres représente la collerette de la bouteille, sinon le numéro du ticket', () {
      final withBottle = TicketData.fromSale(sale(), siteName: 'X');
      expect(withBottle.code, 'BLU-12K-004587');
      expect(withBottle.barcodeData, 'BLU-12K-004587');
      expect(withBottle.number, isNot(withBottle.barcodeData));
      final none = TicketData(
          title: 'BON DE COMMANDE', number: 'BLU-0430', at: DateTime(2026), info: [], lines: [],
          total: 0, paymentLabel: 'Espèces');
      expect(none.code, isNull);
      expect(none.barcodeData, 'BLU-0430');
    });
  });

  group('PDF', () {
    test('caractères hors Latin-1 remplacés pour ne pas disparaître à l\'impression', () {
      expect(pdfSafe('14h – 16h'), '14h - 16h');
      expect(pdfSafe('l’eau'), 'l\'eau');
      expect(pdfSafe('Aïssatou · Keïta é ô ç'), 'Aïssatou · Keïta é ô ç');
      expect(pdfSafe('→'), '?');
    });

    test('le PDF est généré, avec accents et code-barres', () async {
      final t = TicketData.fromSale(sale(type: SaleType.firstBottle), siteName: 'Relais Taouyah', vendorName: 'Saran Keïta');
      final bytes = await buildTicketPdf(t);
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(bytes.length, greaterThan(2000));
    });
  });

  group('écran', () {
    testWidgets('ticket virtuel : titre, lignes, total, code-barres, boutons', (t) async {
      await t.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final data = TicketData.fromSale(sale(type: SaleType.firstBottle), siteName: 'Relais Taouyah', vendorName: 'Saran Keïta');
      await t.pumpWidget(MaterialApp(home: TicketScreen(data: data)));
      await t.pumpAndSettle();

      expect(find.text('TICKET DE VENTE'), findsOneWidget);
      expect(find.text('BLUE ENERGY'), findsOneWidget);
      expect(find.text('Consigne bouteille'), findsOneWidget);
      expect(find.text(gnf(393500, withUnit: true)), findsOneWidget);
      // le code-barres représente la collerette de la bouteille, le numéro du ticket reste lisible
      expect(data.barcodeData, 'BLU-12K-004587');
      expect(find.text('BLU-12K-004587'), findsWidgets);
      expect(find.text('QR DE LA BOUTEILLE'), findsOneWidget);
      expect(find.text('N° ${data.number}'), findsOneWidget);
      expect(find.text('MERCI'), findsOneWidget);
      expect(find.text('Imprimer'), findsOneWidget);
      expect(find.text('Partager PDF'), findsOneWidget);
      expect(t.takeException(), isNull);
    });

    testWidgets('toucher une vente ouvre son ticket', (t) async {
      SharedPreferences.setMockInitialValues({});
      final app = AppState(await LocalStore.open(), ApiClient());
      app.session = const UserSession(
          phone: '651230000', name: 'Saran Keïta', role: Role.vendor, token: 'demo', siteId: 'taouyah');
      await t.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(AppScope(
        state: app,
        child: MaterialApp(home: Scaffold(body: SaleTile(sale: sale()))),
      ));

      await t.tap(find.text('BLU-12K-004587'));
      await t.pumpAndSettle();
      expect(find.byType(TicketScreen), findsOneWidget);
      expect(find.text('Saran Keïta'), findsOneWidget, reason: 'vendeur du ticket');
      expect(find.text(gnf(143500, withUnit: true)), findsOneWidget);
    });
  });
}
