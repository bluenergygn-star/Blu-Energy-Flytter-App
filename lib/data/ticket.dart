import '../core/i18n.dart';
import '../core/format.dart';
import 'models.dart';

/// Ligne d'un ticket : libellé, et prix s'il y en a un.
/// Une ligne de détail (sans prix) s'affiche en retrait, en plus petit.
class TicketLine {
  const TicketLine(this.label, {this.price, this.detail = false});
  final String label;
  final String? price;
  final bool detail;
}

/// Contenu d'un ticket de caisse : le même objet sert à l'aperçu à l'écran
/// et au PDF imprimé, pour que les deux soient identiques.
class TicketData {
  const TicketData({
    required this.title,
    required this.number,
    required this.at,
    required this.info,
    required this.lines,
    required this.total,
    required this.paymentLabel,
    this.code,
    this.note,
    this.noteIsAlert = false,
    this.thanks = 'MERCI',
  });

  /// TICKET DE VENTE, TICKET DE LIVRAISON, BON DE COMMANDE
  final String title;

  /// Numéro lisible, aussi encodé dans le code-barres.
  final String number;
  final DateTime at;

  /// Code QR de la collerette de la bouteille (BLU-12K-004587), imprimé en code-barres :
  /// le client le scanne pour vérifier que c'est la bouteille préparée pour lui.
  final String? code;

  /// Ce que représente le code-barres : la bouteille s'il y en a une, sinon le numéro du ticket.
  String get barcodeData => code ?? number;

  /// Paires libellé / valeur sous le nom de la société (Adresse, Date, Vendeur…).
  final List<(String, String)> info;
  final List<TicketLine> lines;
  final int total;
  final String paymentLabel;
  final String? note;
  final bool noteIsAlert;
  final String thanks;

  static const company = 'BLUE ENERGY';
  static String get baseline => tr('Livré. Pesé. Sécurisé.', 'Delivered. Weighed. Secured.');

  String get totalText => gnf(total, withUnit: true);

  /// Nom de fichier du PDF.
  String get fileName => 'ticket-$number.pdf';

  // --------------------------------------------------------------------
  // Vente au comptoir (vendeur)
  // --------------------------------------------------------------------
  factory TicketData.fromSale(Sale s, {required String siteName, String? siteAddress, String? vendorName}) {
    final first = s.type == SaleType.firstBottle;
    return TicketData(
      title: tr('TICKET DE VENTE', 'SALES RECEIPT'),
      number: 'V${_stamp(s.scannedAt)}${_check(s.id)}',
      at: s.scannedAt,
      code: s.bottleCode,
      info: [
        (tr('Site', 'Site'), siteName),
        if (siteAddress != null && siteAddress.isNotEmpty) (tr('Adresse', 'Address'), siteAddress),
        ('Date', _dateTime(s.scannedAt)),
        (tr('Vendeur', 'Seller'), vendorName ?? s.vendorPhone),
        if (s.customerName != null && s.customerName!.isNotEmpty) (tr('Client', 'Customer'), s.customerName!),
        if (s.customerPhone != null && s.customerPhone!.isNotEmpty)
          (s.customerName != null && s.customerName!.isNotEmpty ? tr('Tél.', 'Phone') : tr('Client', 'Customer'), '+224 ${s.customerPhone}'),
      ],
      lines: [
        TicketLine(first ? tr('Gaz ${s.format.label}', 'Gas ${s.format.label}') : tr('Recharge ${s.format.label}', 'Refill ${s.format.label}'), price: gnf(s.format.price)),
        if (first) TicketLine(tr('Consigne bouteille', 'Bottle deposit'), price: gnf(s.format.deposit)),
        TicketLine(tr('Bouteille ${s.bottleCode}', 'Bottle ${s.bottleCode}'), detail: true),
        if (s.emptyReturned != null) TicketLine(tr('Vide repris ${s.emptyReturned}', 'Empty returned ${s.emptyReturned}'), detail: true),
        TicketLine(first ? tr('Première bouteille', 'First bottle') : tr('Échange bouteille vide', 'Empty bottle exchange'), detail: true),
      ],
      total: s.amount,
      paymentLabel: s.payment.label,
      note: switch (s.sync) {
        SyncStatus.rejected => tr('VENTE REFUSÉE${s.rejectReason == null ? '' : ' : ${s.rejectReason}'}', 'SALE REJECTED${s.rejectReason == null ? '' : ': ${s.rejectReason}'}'),
        SyncStatus.pending => tr('En attente d\'envoi au dashboard', 'Waiting to be sent to the dashboard'),
        SyncStatus.synced => null,
      },
      noteIsAlert: s.sync == SyncStatus.rejected,
    );
  }

  // --------------------------------------------------------------------
  // Commande (client)
  // --------------------------------------------------------------------
  factory TicketData.fromOrder(GasOrder o, {String? clientName}) {
    final delivered = o.status == OrderStatus.delivered || o.status == OrderStatus.closed;
    return TicketData(
      title: _title(o.type, delivered),
      number: o.ref,
      at: o.createdAt,
      code: o.bottleCode,
      info: [
        (tr('Commande', 'Order'), o.ref),
        ('Type', o.type.label),
        ('Date', _dateTime(o.createdAt)),
        if (clientName != null) (tr('Client', 'Customer'), clientName),
        if (o.type.isPurchase)
          (tr('Retrait', 'Pickup'), trv(o.address))
        else
          (tr('Adresse', 'Address'), o.landmark.isEmpty ? trv(o.address) : '${trv(o.address)}, ${trv(o.landmark)}'),
        (o.type.isPurchase ? tr('Heure de passage', 'Visit time') : tr('Créneau', 'Time slot'), trv(o.slot)),
        if (o.driverName != null) (tr('Livreur', 'Driver'), o.driverName!),
      ],
      lines: [
        TicketLine(o.type.what(o.format), price: gnf(o.total)),
        if (o.bottleCode != null) TicketLine(tr('Bouteille ${o.bottleCode}', 'Bottle ${o.bottleCode}'), detail: true),
        if (o.weighed != null) TicketLine(tr('Poids constaté ${kg(o.weighed!)}', 'Weight measured ${kg(o.weighed!)}'), detail: true),
        if (delivered && o.type.isGas && o.type.isDelivery)
          TicketLine(tr('Pesée et contrôle faits devant vous', 'Weighed and checked in front of you'), detail: true),
      ],
      total: o.total,
      paymentLabel: o.payment.label,
      note: switch (o.status) {
        OrderStatus.cancelled => tr('COMMANDE ANNULÉE · aucun paiement demandé', 'ORDER CANCELLED · no payment due'),
        OrderStatus.failed => tr('Livraison non aboutie', 'Delivery not completed'),
        OrderStatus.closed || OrderStatus.delivered => null,
        _ => tr('Commande ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}', 'Order ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}'),
      },
      noteIsAlert: o.status == OrderStatus.cancelled || o.status == OrderStatus.failed,
    );
  }

  static String _title(OrderType t, bool done) => switch ((t.isPurchase, done)) {
        (true, true) => tr('TICKET D\'ACHAT', 'PURCHASE RECEIPT'),
        (true, false) => tr('BON DE RETRAIT', 'PICKUP SLIP'),
        (false, true) => tr('TICKET DE LIVRAISON', 'DELIVERY RECEIPT'),
        (false, false) => tr('BON DE COMMANDE', 'ORDER SLIP'),
      };

  static String _payWhen(OrderType t) => t.isPurchase ? tr('à payer au retrait', 'pay on pickup') : tr('à payer à la livraison', 'pay on delivery');

  // --------------------------------------------------------------------
  // Commande d'un client suivie par le vendeur du site
  // --------------------------------------------------------------------
  factory TicketData.fromSiteOrder(SiteOrder o, {String? siteName}) {
    return TicketData(
      title: _title(o.type, o.done),
      number: o.ref,
      at: o.deliveredAt ?? o.createdAt,
      code: o.bottleCode,
      info: [
        (tr('Commande', 'Order'), o.ref),
        ('Type', o.type.label),
        if (siteName != null && siteName.isNotEmpty) (tr('Site', 'Site'), siteName),
        ('Date', _dateTime(o.deliveredAt ?? o.createdAt)),
        (tr('Client', 'Customer'), o.clientName),
        if (o.clientPhone.isNotEmpty) (tr('Tél.', 'Phone'), '+224 ${o.clientPhone}'),
        if (o.type.isDelivery) (tr('Adresse', 'Address'), o.landmark.isEmpty ? o.area : '${o.area}, ${trv(o.landmark)}'),
        (o.type.isPurchase ? tr('Heure de passage', 'Visit time') : tr('Créneau', 'Time slot'), trv(o.slot)),
        if (o.driverName != null) (tr('Livreur', 'Driver'), o.driverName!),
      ],
      lines: [
        TicketLine(o.type.what(o.format), price: gnf(o.amount)),
        if (o.bottleCode != null) TicketLine(tr('Bouteille ${o.bottleCode}', 'Bottle ${o.bottleCode}'), detail: true),
        if (o.weighed != null) TicketLine(tr('Poids constaté ${kg(o.weighed!)}', 'Weight measured ${kg(o.weighed!)}'), detail: true),
      ],
      total: o.amount,
      paymentLabel: o.payment.label,
      note: switch (o.status) {
        OrderStatus.cancelled => tr('COMMANDE ANNULÉE · aucun paiement demandé', 'ORDER CANCELLED · no payment due'),
        OrderStatus.failed => tr('Livraison non aboutie', 'Delivery not completed'),
        OrderStatus.closed || OrderStatus.delivered => null,
        _ => tr('Commande ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}', 'Order ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}'),
      },
      noteIsAlert: o.status == OrderStatus.cancelled || o.status == OrderStatus.failed,
    );
  }

  // --------------------------------------------------------------------
  // Livraison faite (livreur)
  // --------------------------------------------------------------------
  factory TicketData.fromCourse(Course c, {String? driverName, String? emptyCode}) {
    final empty = c.returnedEmpty ?? emptyCode;
    final at = c.closedAt ?? DateTime.now();
    final checks = c.safety.entries.map((e) => '${trv(e.key)} ${e.value ? 'OK' : tr('à revoir', 'to review')}').join(', ');
    return TicketData(
      title: tr('TICKET DE LIVRAISON', 'DELIVERY RECEIPT'),
      number: c.ref,
      at: at,
      code: c.bottleCode,
      info: [
        (tr('Course', 'Run'), c.ref),
        ('Type', c.type.label),
        ('Date', _dateTime(at)),
        (tr('Client', 'Customer'), c.clientName),
        (tr('Adresse', 'Address'), c.landmark.isEmpty ? c.area : '${c.area}, ${trv(c.landmark)}'),
        if (driverName != null) (tr('Livreur', 'Driver'), driverName),
      ],
      lines: [
        TicketLine(c.type.what(c.format), price: gnf(c.amount)),
        if (c.bottleCode != null) TicketLine(tr('Bouteille ${c.bottleCode}', 'Bottle ${c.bottleCode}'), detail: true),
        if (c.weight != null) TicketLine(tr('Poids constaté ${kg(c.weight!)}', 'Weight measured ${kg(c.weight!)}'), detail: true),
        if (empty != null) TicketLine(tr('Vide repris $empty', 'Empty returned $empty'), detail: true),
        if (checks.isNotEmpty) TicketLine(tr('Contrôles : $checks', 'Checks: $checks'), detail: true),
      ],
      total: c.amount,
      paymentLabel: c.payment.label,
      note: c.status == 'failed' ? tr('Livraison non aboutie', 'Delivery not completed') : (c.receiptSent ? tr('Reçu envoyé par WhatsApp', 'Receipt sent by WhatsApp') : null),
      noteIsAlert: c.status == 'failed',
    );
  }

  static String _dateTime(DateTime d) =>
      '${two(d.day)}/${two(d.month)}/${d.year} ${hhmm(d)}';

  static String _stamp(DateTime d) =>
      '${two(d.year % 100)}${two(d.month)}${two(d.day)}${two(d.hour)}${two(d.minute)}';

  /// Deux chiffres stables tirés de l'identifiant (`hashCode` varie d'une exécution à l'autre).
  static String _check(String id) {
    var h = 0;
    for (final c in id.codeUnits) {
      h = (h * 31 + c) % 100;
    }
    return two(h);
  }
}
