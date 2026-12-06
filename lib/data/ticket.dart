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
  static const baseline = 'Livré. Pesé. Sécurisé.';

  String get totalText => gnf(total, withUnit: true);

  /// Nom de fichier du PDF.
  String get fileName => 'ticket-$number.pdf';

  // --------------------------------------------------------------------
  // Vente au comptoir (vendeur)
  // --------------------------------------------------------------------
  factory TicketData.fromSale(Sale s, {required String siteName, String? siteAddress, String? vendorName}) {
    final first = s.type == SaleType.firstBottle;
    return TicketData(
      title: 'TICKET DE VENTE',
      number: 'V${_stamp(s.scannedAt)}${_check(s.id)}',
      at: s.scannedAt,
      code: s.bottleCode,
      info: [
        ('Site', siteName),
        if (siteAddress != null && siteAddress.isNotEmpty) ('Adresse', siteAddress),
        ('Date', _dateTime(s.scannedAt)),
        ('Vendeur', vendorName ?? s.vendorPhone),
        if (s.customerName != null && s.customerName!.isNotEmpty) ('Client', s.customerName!),
        if (s.customerPhone != null && s.customerPhone!.isNotEmpty)
          (s.customerName != null && s.customerName!.isNotEmpty ? 'Tél.' : 'Client', '+224 ${s.customerPhone}'),
      ],
      lines: [
        TicketLine(first ? 'Gaz ${s.format.label}' : 'Recharge ${s.format.label}', price: gnf(s.format.price)),
        if (first) TicketLine('Consigne bouteille', price: gnf(s.format.deposit)),
        TicketLine('Bouteille ${s.bottleCode}', detail: true),
        if (s.emptyReturned != null) TicketLine('Vide repris ${s.emptyReturned}', detail: true),
        TicketLine(first ? 'Première bouteille' : 'Échange bouteille vide', detail: true),
      ],
      total: s.amount,
      paymentLabel: s.payment.label,
      note: switch (s.sync) {
        SyncStatus.rejected => 'VENTE REFUSÉE${s.rejectReason == null ? '' : ' : ${s.rejectReason}'}',
        SyncStatus.pending => 'En attente d\'envoi au dashboard',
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
        ('Commande', o.ref),
        ('Type', o.type.label),
        ('Date', _dateTime(o.createdAt)),
        if (clientName != null) ('Client', clientName),
        if (o.type.isPurchase)
          ('Retrait', o.address)
        else
          ('Adresse', o.landmark.isEmpty ? o.address : '${o.address}, ${o.landmark}'),
        (o.type.isPurchase ? 'Heure de passage' : 'Créneau', o.slot),
        if (o.driverName != null) ('Livreur', o.driverName!),
      ],
      lines: [
        TicketLine(o.type.what(o.format), price: gnf(o.total)),
        if (o.bottleCode != null) TicketLine('Bouteille ${o.bottleCode}', detail: true),
        if (o.weighed != null) TicketLine('Poids constaté ${kg(o.weighed!)}', detail: true),
        if (delivered && o.type.isGas && o.type.isDelivery)
          const TicketLine('Pesée et contrôle faits devant vous', detail: true),
      ],
      total: o.total,
      paymentLabel: o.payment.label,
      note: switch (o.status) {
        OrderStatus.cancelled => 'COMMANDE ANNULÉE · aucun paiement demandé',
        OrderStatus.failed => 'Livraison non aboutie',
        OrderStatus.closed || OrderStatus.delivered => null,
        _ => 'Commande ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}',
      },
      noteIsAlert: o.status == OrderStatus.cancelled || o.status == OrderStatus.failed,
    );
  }

  static String _title(OrderType t, bool done) => switch ((t.isPurchase, done)) {
        (true, true) => 'TICKET D\'ACHAT',
        (true, false) => 'BON DE RETRAIT',
        (false, true) => 'TICKET DE LIVRAISON',
        (false, false) => 'BON DE COMMANDE',
      };

  static String _payWhen(OrderType t) => t.isPurchase ? 'à payer au retrait' : 'à payer à la livraison';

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
        ('Commande', o.ref),
        ('Type', o.type.label),
        if (siteName != null && siteName.isNotEmpty) ('Site', siteName),
        ('Date', _dateTime(o.deliveredAt ?? o.createdAt)),
        ('Client', o.clientName),
        if (o.clientPhone.isNotEmpty) ('Tél.', '+224 ${o.clientPhone}'),
        if (o.type.isDelivery) ('Adresse', o.landmark.isEmpty ? o.area : '${o.area}, ${o.landmark}'),
        (o.type.isPurchase ? 'Heure de passage' : 'Créneau', o.slot),
        if (o.driverName != null) ('Livreur', o.driverName!),
      ],
      lines: [
        TicketLine(o.type.what(o.format), price: gnf(o.amount)),
        if (o.bottleCode != null) TicketLine('Bouteille ${o.bottleCode}', detail: true),
        if (o.weighed != null) TicketLine('Poids constaté ${kg(o.weighed!)}', detail: true),
      ],
      total: o.amount,
      paymentLabel: o.payment.label,
      note: switch (o.status) {
        OrderStatus.cancelled => 'COMMANDE ANNULÉE · aucun paiement demandé',
        OrderStatus.failed => 'Livraison non aboutie',
        OrderStatus.closed || OrderStatus.delivered => null,
        _ => 'Commande ${o.status.label.toLowerCase()} · ${_payWhen(o.type)}',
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
    final checks = c.safety.entries.map((e) => '${e.key} ${e.value ? 'OK' : 'à revoir'}').join(', ');
    return TicketData(
      title: 'TICKET DE LIVRAISON',
      number: c.ref,
      at: at,
      code: c.bottleCode,
      info: [
        ('Course', c.ref),
        ('Type', c.type.label),
        ('Date', _dateTime(at)),
        ('Client', c.clientName),
        ('Adresse', c.landmark.isEmpty ? c.area : '${c.area}, ${c.landmark}'),
        if (driverName != null) ('Livreur', driverName),
      ],
      lines: [
        TicketLine(c.type.what(c.format), price: gnf(c.amount)),
        if (c.bottleCode != null) TicketLine('Bouteille ${c.bottleCode}', detail: true),
        if (c.weight != null) TicketLine('Poids constaté ${kg(c.weight!)}', detail: true),
        if (empty != null) TicketLine('Vide repris $empty', detail: true),
        if (checks.isNotEmpty) TicketLine('Contrôles : $checks', detail: true),
      ],
      total: c.amount,
      paymentLabel: c.payment.label,
      note: c.status == 'failed' ? 'Livraison non aboutie' : (c.receiptSent ? 'Reçu envoyé par WhatsApp' : null),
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
