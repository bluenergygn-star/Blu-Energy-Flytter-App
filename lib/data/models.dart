/// Modèles de données de l'application blue energy.
/// Les mêmes objets circulent entre l'application, le back-office et le dashboard.
library;

import '../core/i18n.dart';

enum Role { client, driver, vendor }

/// Catégorie d'un compte telle que la renvoie le serveur (noms français de la base
/// ou noms de l'application). Seules les trois catégories de l'application sont admises :
/// le personnel du dashboard (admin, dispatch…) n'a pas d'espace dans l'application.
Role? roleFromServer(Object? name) => switch (name) {
      'client' => Role.client,
      'driver' || 'livreur' => Role.driver,
      'vendor' || 'vendeur' => Role.vendor,
      _ => null,
    };

extension RoleLabel on Role {
  String get label => switch (this) {
        Role.client => tr('Client', 'Customer'),
        Role.driver => tr('Livreur', 'Driver'),
        Role.vendor => tr('Vendeur', 'Seller'),
      };
}

enum BottleFormat { kg6, kg12 }

/// Prix envoyés par le serveur ; sans eux, les valeurs d'origine s'appliquent.
final _refillPrices = <BottleFormat, int>{};
final _deposits = <BottleFormat, int>{};
final _equipmentPrices = <String, int>{};

/// Lignes de la table `prices` : {format, refill_price, deposit}.
void applyServerPrices(Object? rows) {
  if (rows is! List) return;
  for (final r in rows.whereType<Map>()) {
    final f = switch (r['format']) { 'kg6' => BottleFormat.kg6, 'kg12' => BottleFormat.kg12, _ => null };
    if (f == null) continue;
    final price = r['refill_price'], deposit = r['deposit'];
    if (price is num) _refillPrices[f] = price.toInt();
    if (deposit is num) _deposits[f] = deposit.toInt();
  }
}

/// Réponse de `catalog_prices()` : {code, price}.
void applyEquipmentPrices(Object? rows) {
  if (rows is! List) return;
  for (final r in rows.whereType<Map>()) {
    final code = r['code'], price = r['price'];
    if (code is String && price is num) _equipmentPrices[code] = price.toInt();
  }
}

extension BottleFormatX on BottleFormat {
  String get label =>
      this == BottleFormat.kg6 ? '6 kg' : tr('12,5 kg', '12.5 kg');
  double get weight => this == BottleFormat.kg6 ? 6.0 : 12.5;

  /// Prix homologué de la recharge (échange).
  int get price => _refillPrices[this] ?? (this == BottleFormat.kg6 ? 72000 : 143500);

  /// Consigne d'une première bouteille (compte distinct).
  int get deposit => _deposits[this] ?? (this == BottleFormat.kg6 ? 150000 : 250000);
  String get code => this == BottleFormat.kg6 ? '06K' : '12K';

  static BottleFormat fromCode(String c) =>
      c == '06K' ? BottleFormat.kg6 : BottleFormat.kg12;
}

enum PaymentMethod { orangeMoney, momo, cash, wallet }

extension PaymentLabel on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.orangeMoney => 'Orange Money',
        PaymentMethod.momo => 'MTN MoMo',
        PaymentMethod.cash => tr('Espèces', 'Cash'),
        PaymentMethod.wallet => tr('Portefeuille gaz', 'Gas wallet'),
      };
  static PaymentMethod fromName(String n) => PaymentMethod.values
      .firstWhere((p) => p.name == n, orElse: () => PaymentMethod.cash);
}

/// Statut d'envoi vers le back-office (mode hors ligne).
enum SyncStatus { pending, synced, rejected }

class UserSession {
  final String phone;
  final String name;
  final Role role;
  final String token;

  /// Pour un vendeur : site (dépôt ou point relais) qu'il tient.
  final String? siteId;

  const UserSession({
    required this.phone,
    required this.name,
    required this.role,
    required this.token,
    this.siteId,
  });

  UserSession copyWith({String? name}) => UserSession(
        phone: phone,
        name: name ?? this.name,
        role: role,
        token: token,
        siteId: siteId,
      );

  Map<String, dynamic> toJson() => {
        'phone': phone,
        'name': name,
        'role': role.name,
        'token': token,
        'siteId': siteId,
      };

  /// Une catégorie inconnue n'est jamais remplacée par « client » : on refuse la session.
  factory UserSession.fromJson(Map<String, dynamic> j) {
    final role = roleFromServer(j['role']);
    if (role == null)
      throw FormatException(tr('Catégorie de compte inconnue : ${j['role']}',
          'Unknown account category: ${j['role']}'));
    return UserSession(
      phone: j['phone'] as String,
      name: j['name'] as String,
      role: role,
      token: j['token'] as String,
      siteId: (j['siteId'] ?? j['site_id']) as String?,
    );
  }
}

class Depot {
  final String id;
  final String name;
  final bool isRelay;
  final String address;

  /// Distance au client ; null tant que sa position n'est pas connue.
  final double? distanceKm;
  final int stock6;
  final int stock12;

  /// Horaires d'ouverture, en minutes depuis minuit. Le statut Ouvert / Fermé en découle :
  /// le vendeur règle ses heures, personne ne bascule le statut à la main.
  final int opensMin;
  final int closesMin;

  /// Fermeture exceptionnelle décidée par le dashboard (le point reste fermé malgré ses heures).
  final bool forceClosed;

  /// Position relative sur la carte stylisée (0..1).
  final double mapX;
  final double mapY;
  final double? latitude;
  final double? longitude;

  const Depot({
    required this.id,
    required this.name,
    required this.isRelay,
    required this.address,
    this.distanceKm,
    required this.stock6,
    required this.stock12,
    required this.opensMin,
    required this.closesMin,
    this.forceClosed = false,
    this.mapX = 0,
    this.mapY = 0,
    this.latitude,
    this.longitude,
  });

  /// Ligne de `public_sites` ; null si elle ne permet pas d'afficher le point.
  /// [known] complète les champs qu'un serveur pas encore migré ne renvoie pas.
  static Depot? fromServer(Map<String, dynamic> j, {Depot? known}) {
    final code = j['code'] as String?;
    final name = (j['name'] as String?) ?? known?.name;
    if (code == null || name == null) return null;
    return Depot(
      id: code,
      name: name,
      isRelay: j['kind'] == null ? known?.isRelay ?? false : j['kind'] == 'relais',
      address: (j['address'] as String?) ?? known?.address ?? '',
      stock6: (j['full_6'] as num?)?.toInt() ?? known?.stock6 ?? 0,
      stock12: (j['full_12'] as num?)?.toInt() ?? known?.stock12 ?? 0,
      opensMin: parseClock(j['opens']) ?? known?.opensMin ?? 7 * 60,
      closesMin: parseClock(j['closes']) ?? known?.closesMin ?? 20 * 60,
      forceClosed: j['is_open'] is bool ? !(j['is_open'] as bool) : known?.forceClosed ?? false,
      latitude: (j['lat'] as num?)?.toDouble() ?? known?.latitude,
      longitude: (j['lng'] as num?)?.toDouble() ?? known?.longitude,
    );
  }

  /// Copie gardée sur le téléphone (la distance est recalculée).
  Map<String, dynamic> toJson() => {
        'code': id,
        'name': name,
        'kind': isRelay ? 'relais' : 'depot',
        'address': address,
        'lat': latitude,
        'lng': longitude,
        'opens': clock(opensMin),
        'closes': clock(closesMin),
        'is_open': !forceClosed,
        'full_6': stock6,
        'full_12': stock12,
      };

  Depot withDistance(double? km) => Depot(
        id: id,
        name: name,
        isRelay: isRelay,
        address: address,
        distanceKm: km,
        stock6: stock6,
        stock12: stock12,
        opensMin: opensMin,
        closesMin: closesMin,
        forceClosed: forceClosed,
        mapX: mapX,
        mapY: mapY,
        latitude: latitude,
        longitude: longitude,
      );

  /// Les plus proches d'abord ; sans position connue, par nom.
  static int byDistance(Depot a, Depot b) {
    final x = a.distanceKm, y = b.distanceKm;
    if (x != null && y != null) return x.compareTo(y);
    if (x != null) return -1;
    if (y != null) return 1;
    return a.name.compareTo(b.name);
  }

  /// « 7h », « 20h30 »
  static String hourLabel(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    if (isEnglish) return '$h:${m.toString().padLeft(2, '0')}';
    return m == 0 ? '${h}h' : '${h}h${m.toString().padLeft(2, '0')}';
  }

  /// « 07:00 », format échangé avec le serveur.
  static String clock(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  /// Lit « 07:00 » ou « 07:00:00 ».
  static int? parseClock(Object? v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch('$v');
    if (m == null) return null;
    final h = int.parse(m.group(1)!), mi = int.parse(m.group(2)!);
    return h > 23 || mi > 59 ? null : h * 60 + mi;
  }

  String get opens => hourLabel(opensMin);
  String get closes => hourLabel(closesMin);

  /// Ouvert à cet instant : dans les heures d'ouverture (la nuit est permise : 20h → 2h)
  /// et pas fermé exceptionnellement.
  bool isOpenAt(DateTime now) {
    if (forceClosed) return false;
    final m = now.hour * 60 + now.minute;
    return opensMin < closesMin
        ? m >= opensMin && m < closesMin
        : m >= opensMin || m < closesMin;
  }

  bool get open => isOpenAt(DateTime.now());

  Depot copyWith(
          {int? stock6,
          int? stock12,
          int? opensMin,
          int? closesMin,
          bool? forceClosed}) =>
      Depot(
        id: id,
        name: name,
        isRelay: isRelay,
        address: address,
        distanceKm: distanceKm,
        stock6: stock6 ?? this.stock6,
        stock12: stock12 ?? this.stock12,
        opensMin: opensMin ?? this.opensMin,
        closesMin: closesMin ?? this.closesMin,
        forceClosed: forceClosed ?? this.forceClosed,
        mapX: mapX,
        mapY: mapY,
        latitude: latitude,
        longitude: longitude,
      );
}

enum OrderStatus {
  received,
  assigned,
  prepared,
  onTheWay,
  delivered,
  closed,
  failed,
  cancelled
}

extension OrderStatusLabel on OrderStatus {
  /// Tant que la bouteille n'est pas préparée, le client peut annuler.
  bool get cancellable =>
      this == OrderStatus.received || this == OrderStatus.assigned;

  String get label => switch (this) {
        OrderStatus.cancelled => tr('Annulée', 'Cancelled'),
        OrderStatus.received => tr('Reçue', 'Received'),
        OrderStatus.assigned => tr('Affectée', 'Assigned'),
        OrderStatus.prepared => tr('Préparée', 'Prepared'),
        OrderStatus.onTheWay => tr('En route', 'On the way'),
        OrderStatus.delivered => tr('Livrée', 'Delivered'),
        OrderStatus.closed => tr('Clôturée', 'Closed'),
        OrderStatus.failed => tr('Échec', 'Failed'),
      };
}

/// Statut du back-office (recue, affectee, preparee, en_route, livree…) vers celui de l'application.
OrderStatus orderStatusFromServer(String? s) => switch (s) {
      'affectee' => OrderStatus.assigned,
      'preparee' => OrderStatus.prepared,
      'en_route' => OrderStatus.onTheWay,
      'livree' => OrderStatus.delivered,
      'cloturee' => OrderStatus.closed,
      'echec' => OrderStatus.failed,
      'annulee' => OrderStatus.cancelled,
      _ => OrderStatus.received,
    };

/// Résultat du scan de la bouteille reçue, comparée à celle préparée pour la commande.
enum BottleCheck {
  /// Même numéro de série que la bouteille préparée.
  match,

  /// Autre bouteille que celle de la commande.
  mismatch,

  /// Le numéro de la bouteille préparée n'est pas (encore) connu du téléphone.
  unknown,

  /// Ce n'est pas une collerette blue energy.
  invalid,
}

/// Ce que la commande contient : du gaz, ou du matériel à remplacer (détendeur, tuyau, joint).
enum OrderItem { gas, equipment }

/// Comment le client la reçoit : livrée chez lui par un livreur, ou achetée au point de vente.
enum OrderMode { delivery, purchase }

/// Matériel que le client peut commander pour remplacer une pièce usée.
class EquipmentOffer {
  const EquipmentOffer(this.code, this.name, this.defaultPrice);
  final String code;
  final String name;
  final int defaultPrice;
  int get price => _equipmentPrices[code] ?? defaultPrice;
}

const equipmentCatalog = <EquipmentOffer>[
  EquipmentOffer('detendeur', 'Détendeur', 85000),
  EquipmentOffer('tuyau', 'Tuyau 1,5 m', 35000),
  EquipmentOffer('joint', 'Joint', 5000),
];

/// Type d'une commande, connu du client, du vendeur et du livreur :
/// achat ou livraison, de gaz ou de matériel à remplacer.
class OrderType {
  const OrderType({
    this.item = OrderItem.gas,
    this.mode = OrderMode.delivery,
    this.itemCode,
    this.itemName,
    this.qty = 1,
  });

  final OrderItem item;
  final OrderMode mode;

  /// Matériel seulement : code du catalogue (detendeur, tuyau, joint), nom affiché, quantité.
  final String? itemCode;
  final String? itemName;
  final int qty;

  bool get isGas => item == OrderItem.gas;
  bool get isEquipment => item == OrderItem.equipment;
  bool get isPurchase => mode == OrderMode.purchase;
  bool get isDelivery => mode == OrderMode.delivery;

  /// « Livraison de gaz », « Achat de gaz », « Livraison de matériel », « Achat de matériel »
  String get label => tr(
      '${isPurchase ? 'Achat' : 'Livraison'} de ${isGas ? 'gaz' : 'matériel'}',
      '${isGas ? 'Gas' : 'Equipment'} ${isPurchase ? 'purchase' : 'delivery'}');

  /// Ce qui est commandé : « Recharge 12,5 kg » ou « Détendeur × 2 ».
  String what(BottleFormat f) => isGas
      ? '${isPurchase ? tr('Gaz', 'Gas') : tr('Recharge', 'Refill')} ${f.label}'
      : '${itemName == null ? tr('Matériel', 'Equipment') : trv(itemName!)}${qty > 1 ? ' × $qty' : ''}';

  int get unitPrice =>
      equipmentCatalog.where((e) => e.code == itemCode).firstOrNull?.price ?? 0;

  /// Montant : prix homologué du gaz, ou prix du matériel × quantité.
  int amountFor(BottleFormat f) => isGas ? f.price : unitPrice * qty;

  Map<String, dynamic> toJson() => {
        'item': item.name,
        'mode': mode.name,
        'itemCode': itemCode,
        'itemName': itemName,
        'qty': qty,
      };

  factory OrderType.fromJson(Object? j) {
    if (j is! Map) return const OrderType();
    return OrderType(
      item: OrderItem.values.asNameMap()[j['item']] ?? OrderItem.gas,
      mode: OrderMode.values.asNameMap()[j['mode']] ?? OrderMode.delivery,
      itemCode: j['itemCode'] as String?,
      itemName: j['itemName'] as String?,
      qty: (j['qty'] as num?)?.toInt() ?? 1,
    );
  }

  /// Format envoyé au back-office (colonnes kind, mode, item_code, item_name, item_qty).
  Map<String, dynamic> serverJson() => {
        'kind': isGas ? 'gaz' : 'materiel',
        'mode': isPurchase ? 'achat' : 'livraison',
        'item': itemCode,
        'itemName': itemName,
        'qty': qty,
      };

  /// Lit une ligne du back-office : `my_orders`, `vendor_orders`.
  factory OrderType.fromServer(Map<String, dynamic> r) => OrderType(
        item: r['kind'] == 'materiel' ? OrderItem.equipment : OrderItem.gas,
        mode: r['mode'] == 'achat' ? OrderMode.purchase : OrderMode.delivery,
        itemCode: r['item_code'] as String?,
        itemName: r['item_name'] as String?,
        qty: (r['item_qty'] as num?)?.toInt() ?? 1,
      );
}

class GasOrder {
  /// Référence affichée : provisoire tant que le serveur n'a pas donné la sienne.
  String ref;

  /// Identifiant d'envoi unique, pour retrouver la commande sur le serveur.
  String? clientRef;
  final BottleFormat format;
  final String address;
  final String landmark;
  final String slot;
  final PaymentMethod payment;
  final DateTime createdAt;
  OrderStatus status;
  SyncStatus sync;
  String? driverName;
  String? bottleCode;
  double? weighed;

  /// Gaz ou matériel, achat au point de vente ou livraison.
  final OrderType type;

  /// Achat : point de vente où le client vient retirer sa commande.
  final String? siteId;

  /// Bouteille scannée par le client à la réception (null tant qu'il n'a pas scanné).
  String? scannedBottle;

  /// Payée en ligne (Chap Chap Pay) ou encaissée à la remise.
  bool paid;

  /// Note du client (1 à 5) et commentaire, après la livraison.
  int? rating;
  String? ratingComment;

  /// Le serveur accepte les notes pour cette commande (`my_orders` renvoie `client_rating`).
  bool ratingOpen;

  /// Paiement en ligne possible : Orange Money ou MTN MoMo, pas encore payée, commande encore valable.
  bool get canPayOnline =>
      !paid &&
      (payment == PaymentMethod.orangeMoney || payment == PaymentMethod.momo) &&
      status != OrderStatus.cancelled &&
      status != OrderStatus.failed &&
      status != OrderStatus.closed;

  GasOrder({
    required this.ref,
    this.clientRef,
    required this.format,
    required this.address,
    required this.landmark,
    required this.slot,
    required this.payment,
    required this.createdAt,
    this.status = OrderStatus.received,
    this.sync = SyncStatus.pending,
    this.driverName,
    this.bottleCode,
    this.weighed,
    this.scannedBottle,
    this.paid = false,
    this.type = const OrderType(),
    this.siteId,
    this.rating,
    this.ratingComment,
    this.ratingOpen = false,
  });

  int get total => type.amountFor(format);

  /// Commande telle que la renvoie `my_orders` : sert à retrouver l'historique des recharges
  /// (autre téléphone, application réinstallée, commande prise par WhatsApp ou téléphone).
  factory GasOrder.fromServer(Map<String, dynamic> r) => GasOrder(
        ref: r['ref'] as String,
        format: r['format'] == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12,
        address: (r['area'] as String?)?.isNotEmpty == true
            ? r['area'] as String
            : tr('Adresse non précisée', 'No address given'),
        landmark: (r['landmark'] as String?) ?? '',
        slot: (r['slot'] as String?) ?? '',
        payment: switch (r['payment']) {
          'orange_money' => PaymentMethod.orangeMoney,
          'momo' => PaymentMethod.momo,
          'portefeuille' => PaymentMethod.wallet,
          _ => PaymentMethod.cash,
        },
        createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ??
            DateTime.now(),
        status: orderStatusFromServer(r['status'] as String?),
        sync: SyncStatus.synced,
        driverName: r['driver'] as String?,
        bottleCode: r['bottle'] as String?,
        weighed: (r['weighed_kg'] as num?)?.toDouble(),
        type: OrderType.fromServer(r),
        siteId: r['site'] as String?,
        paid: r['paid'] == true,
        rating: (r['client_rating'] as num?)?.toInt(),
        ratingComment: r['client_comment'] as String?,
        ratingOpen: r.containsKey('client_rating'),
      );

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'clientRef': clientRef,
        'format': format.name,
        'type': type.toJson(),
        'siteId': siteId,
        'address': address,
        'landmark': landmark,
        'slot': slot,
        'payment': payment.name,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'sync': sync.name,
        'driverName': driverName,
        'bottleCode': bottleCode,
        'weighed': weighed,
        'scannedBottle': scannedBottle,
        'paid': paid,
        'rating': rating,
        'ratingComment': ratingComment,
        'ratingOpen': ratingOpen,
      };

  factory GasOrder.fromJson(Map<String, dynamic> j) => GasOrder(
        ref: j['ref'] as String,
        clientRef: j['clientRef'] as String?,
        format: BottleFormat.values.byName(j['format'] as String),
        address: j['address'] as String,
        landmark: j['landmark'] as String,
        slot: j['slot'] as String,
        payment: PaymentLabel.fromName(j['payment'] as String),
        createdAt: DateTime.parse(j['createdAt'] as String),
        status: OrderStatus.values.byName(j['status'] as String),
        sync: SyncStatus.values.byName(j['sync'] as String),
        driverName: j['driverName'] as String?,
        bottleCode: j['bottleCode'] as String?,
        weighed: (j['weighed'] as num?)?.toDouble(),
        scannedBottle: j['scannedBottle'] as String?,
        paid: j['paid'] == true,
        rating: (j['rating'] as num?)?.toInt(),
        ratingComment: j['ratingComment'] as String?,
        ratingOpen: j['ratingOpen'] == true,
        type: OrderType.fromJson(j['type']),
        siteId: j['siteId'] as String?,
      );
}

/// Course affectée à un livreur depuis le dashboard.
class Course {
  final String ref;
  final String clientName;
  final String clientSince;
  final int clientOrders;
  final String area;
  final String landmark;
  final String note;
  final BottleFormat format;
  final String slot;
  final PaymentMethod payment;

  /// Livraison de gaz ou de matériel à remplacer.
  final OrderType type;
  String status; // 'ready' | 'toPrepare' | 'inProgress' | 'done' | 'failed'
  String? bottleCode;
  double? weight;
  Map<String, bool> safety;
  String? returnedEmpty;
  bool receiptSent;

  /// Heure de clôture de la course (sert à dater le ticket de livraison).
  DateTime? closedAt;

  /// Point GPS de la livraison, quand le client l'a donné.
  double? lat;
  double? lng;

  Course({
    required this.ref,
    required this.clientName,
    required this.clientSince,
    required this.clientOrders,
    required this.area,
    required this.landmark,
    required this.note,
    required this.format,
    required this.slot,
    required this.payment,
    required this.status,
    this.type = const OrderType(),
    this.bottleCode,
    this.weight,
    Map<String, bool>? safety,
    this.returnedEmpty,
    this.receiptSent = false,
    this.lat,
    this.lng,
  }) : safety = safety ?? {'Détendeur': true, 'Tuyau': true, 'Joint': true};

  int get amount => type.amountFor(format);
}

/// Bouteille suivie individuellement (module parc).
class Bottle {
  final String serial;
  final BottleFormat format;
  final String requalified;
  final String nextRequalification;
  final double? lastWeight;
  final String lastWeightDate;
  final List<String> history;

  const Bottle({
    required this.serial,
    required this.format,
    required this.requalified,
    required this.nextRequalification,
    required this.lastWeight,
    required this.lastWeightDate,
    required this.history,
  });

  /// Ligne de la table `bottles` (champ `bottle` de `my_workspace`), ou null.
  static Bottle? fromServer(Object? row) {
    if (row is! Map || row['serial'] is! String) return null;
    String month(Object? v) {
      final d = DateTime.tryParse('${v ?? ''}');
      return d == null ? '' : '${d.month.toString().padLeft(2, '0')}/${d.year}';
    }

    final weighed = DateTime.tryParse('${row['last_weighed_at'] ?? ''}')?.toLocal();
    return Bottle(
      serial: row['serial'] as String,
      format: row['format'] == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12,
      requalified: month(row['requalified_on']),
      nextRequalification: month(row['next_requalification']),
      lastWeight: (row['last_weight'] as num?)?.toDouble(),
      lastWeightDate: weighed == null
          ? ''
          : '${weighed.day.toString().padLeft(2, '0')}/${weighed.month.toString().padLeft(2, '0')}/${weighed.year}',
      history: const [],
    );
  }
}

/// Adresse de livraison enregistrée par le client sur son téléphone.
class SavedAddress {
  const SavedAddress({required this.label, required this.landmark, this.lat, this.lng});
  final String label;
  final String landmark;
  final double? lat;
  final double? lng;

  bool get hasPoint => lat != null && lng != null;

  Map<String, dynamic> toJson() => {'label': label, 'landmark': landmark, 'lat': lat, 'lng': lng};
  factory SavedAddress.fromJson(Map<String, dynamic> j) => SavedAddress(
        label: j['label'] as String,
        landmark: (j['landmark'] as String?) ?? '',
        lat: (j['lat'] as num?)?.toDouble(),
        lng: (j['lng'] as num?)?.toDouble(),
      );
}

enum SaleType { exchange, firstBottle }

extension SaleTypeLabel on SaleType {
  String get label => this == SaleType.exchange
      ? tr('Échange', 'Exchange')
      : tr('1re bouteille + consigne', '1st bottle + deposit');
}

/// Vente scannée au comptoir par un vendeur. Enregistrée d'abord sur le
/// téléphone, puis envoyée au dashboard (immédiatement ou à la reconnexion).
class Sale {
  final String id;
  final String bottleCode;
  final BottleFormat format;
  final SaleType type;
  final PaymentMethod payment;
  final int amount;
  final String? emptyReturned;
  final String? customerPhone;
  final String? customerName;
  final String siteId;
  final String vendorPhone;

  /// Heure réelle du scan (conservée même si l'envoi est différé).
  final DateTime scannedAt;
  DateTime? syncedAt;
  SyncStatus sync;
  String? rejectReason;

  Sale({
    required this.id,
    required this.bottleCode,
    required this.format,
    required this.type,
    required this.payment,
    required this.amount,
    required this.siteId,
    required this.vendorPhone,
    required this.scannedAt,
    this.emptyReturned,
    this.customerPhone,
    this.customerName,
    this.syncedAt,
    this.sync = SyncStatus.pending,
    this.rejectReason,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'bottleCode': bottleCode,
        'format': format.name,
        'type': type.name,
        'payment': payment.name,
        'amount': amount,
        'emptyReturned': emptyReturned,
        'customerPhone': customerPhone,
        'customerName': customerName,
        'siteId': siteId,
        'vendorPhone': vendorPhone,
        'scannedAt': scannedAt.toIso8601String(),
        'syncedAt': syncedAt?.toIso8601String(),
        'sync': sync.name,
        'rejectReason': rejectReason,
      };

  factory Sale.fromJson(Map<String, dynamic> j) => Sale(
        id: j['id'] as String,
        bottleCode: j['bottleCode'] as String,
        format: BottleFormat.values.byName(j['format'] as String),
        type: SaleType.values.byName(j['type'] as String),
        payment: PaymentLabel.fromName(j['payment'] as String),
        amount: (j['amount'] as num).toInt(),
        emptyReturned: j['emptyReturned'] as String?,
        customerPhone: j['customerPhone'] as String?,
        customerName: j['customerName'] as String?,
        siteId: j['siteId'] as String,
        vendorPhone: j['vendorPhone'] as String,
        scannedAt: DateTime.parse(j['scannedAt'] as String),
        syncedAt: j['syncedAt'] == null
            ? null
            : DateTime.parse(j['syncedAt'] as String),
        sync: SyncStatus.values.byName(j['sync'] as String),
        rejectReason: j['rejectReason'] as String?,
      );
}

/// Commande d'un client rattachée au site du vendeur (dépôt ou point relais).
/// Le vendeur la suit de la réception jusqu'à la livraison ; le statut vient
/// du dashboard.
class SiteOrder {
  SiteOrder({
    required this.ref,
    required this.clientName,
    required this.clientPhone,
    required this.format,
    required this.area,
    required this.landmark,
    required this.slot,
    required this.payment,
    required this.createdAt,
    this.status = OrderStatus.received,
    this.driverName,
    this.bottleCode,
    this.weighed,
    this.deliveredAt,
    this.type = const OrderType(),
  });

  final String ref;
  final String clientName;

  /// Achat ou livraison, de gaz ou de matériel à remplacer.
  final OrderType type;

  /// Numéro sans indicatif (622450000).
  final String clientPhone;
  final BottleFormat format;
  final String area;
  final String landmark;
  final String slot;
  final PaymentMethod payment;
  final DateTime createdAt;
  OrderStatus status;
  String? driverName;
  String? bottleCode;
  double? weighed;
  DateTime? deliveredAt;

  int get amount => type.amountFor(format);

  /// Commande encore à suivre (ni livrée, ni clôturée, ni annulée, ni en échec).
  bool get open => switch (status) {
        OrderStatus.received ||
        OrderStatus.assigned ||
        OrderStatus.prepared ||
        OrderStatus.onTheWay =>
          true,
        _ => false,
      };

  bool get done =>
      status == OrderStatus.delivered || status == OrderStatus.closed;

  /// Rang de l'étape dans le parcours normal (0 reçue … 4 livrée), -1 si interrompue.
  int get step => switch (status) {
        OrderStatus.received => 0,
        OrderStatus.assigned => 1,
        OrderStatus.prepared => 2,
        OrderStatus.onTheWay => 3,
        OrderStatus.delivered || OrderStatus.closed => 4,
        _ => -1,
      };

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'clientName': clientName,
        'clientPhone': clientPhone,
        'format': format.name,
        'area': area,
        'landmark': landmark,
        'slot': slot,
        'payment': payment.name,
        'createdAt': createdAt.toIso8601String(),
        'status': status.name,
        'driverName': driverName,
        'bottleCode': bottleCode,
        'weighed': weighed,
        'deliveredAt': deliveredAt?.toIso8601String(),
        'type': type.toJson(),
      };

  factory SiteOrder.fromJson(Map<String, dynamic> j) => SiteOrder(
        ref: j['ref'] as String,
        clientName: (j['clientName'] as String?) ?? tr('Client', 'Customer'),
        clientPhone: (j['clientPhone'] as String?) ?? '',
        format:
            BottleFormat.values.asNameMap()[j['format']] ?? BottleFormat.kg12,
        area: (j['area'] as String?) ?? '',
        landmark: (j['landmark'] as String?) ?? '',
        slot: (j['slot'] as String?) ?? '',
        payment: PaymentLabel.fromName((j['payment'] as String?) ?? 'cash'),
        createdAt: DateTime.parse(j['createdAt'] as String),
        status:
            OrderStatus.values.asNameMap()[j['status']] ?? OrderStatus.received,
        driverName: j['driverName'] as String?,
        bottleCode: j['bottleCode'] as String?,
        weighed: (j['weighed'] as num?)?.toDouble(),
        deliveredAt: j['deliveredAt'] == null
            ? null
            : DateTime.parse(j['deliveredAt'] as String),
        type: OrderType.fromJson(j['type']),
      );

  /// Ligne renvoyée par la fonction `vendor_orders` du back-office
  /// (statuts français : recue, affectee, preparee, en_route, livree…).
  factory SiteOrder.fromServer(Map<String, dynamic> j) {
    final fmt = (j['format'] as String?) == 'kg6'
        ? BottleFormat.kg6
        : BottleFormat.kg12;
    final pay = switch (j['payment'] as String?) {
      'orange_money' || 'orangeMoney' => 'orangeMoney',
      'momo' => 'momo',
      'portefeuille' || 'wallet' => 'wallet',
      _ => 'cash',
    };
    return SiteOrder(
      ref: j['ref'] as String,
      clientName: (j['client'] as String?) ?? tr('Client', 'Customer'),
      clientPhone: (j['phone'] as String?) ?? '',
      format: fmt,
      area: (j['area'] as String?) ?? '',
      landmark: (j['landmark'] as String?) ?? '',
      slot: (j['slot'] as String?) ?? '',
      payment: PaymentLabel.fromName(pay),
      createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
      status: orderStatusFromServer(j['status'] as String?),
      driverName: j['driver'] as String?,
      bottleCode: j['bottle'] as String?,
      weighed: (j['weighed_kg'] as num?)?.toDouble(),
      deliveredAt: j['delivered_at'] == null
          ? null
          : DateTime.parse(j['delivered_at'] as String).toLocal(),
      type: OrderType.fromServer(j),
    );
  }
}

/// Client d'un site : regroupe ses commandes et ses achats au comptoir
/// (même numéro de téléphone). Calculé, jamais enregistré.
class SiteClient {
  SiteClient({required this.phone, required this.name});

  /// Numéro sans indicatif ; clé du client.
  final String phone;
  String name;
  final List<SiteOrder> orders = [];
  final List<Sale> sales = [];

  int get purchases => sales.length + orders.where((o) => o.done).length;

  /// Montant total des achats (ventes acceptées + commandes livrées).
  int get spent =>
      sales
          .where((s) => s.sync != SyncStatus.rejected)
          .fold(0, (t, s) => t + s.amount) +
      orders.where((o) => o.done).fold(0, (t, o) => t + o.amount);

  int get openOrders => orders.where((o) => o.open).length;

  DateTime? get lastActivity {
    final all = <DateTime>[
      for (final o in orders) o.createdAt,
      for (final s in sales) s.scannedAt,
    ];
    if (all.isEmpty) return null;
    all.sort();
    return all.last;
  }
}

/// Stock de bouteilles d'un point de vente.
class SiteStock {
  int full6;
  int full12;
  int empty6;
  int empty12;
  final int capacity6;
  final int capacity12;
  final int threshold6;
  final int threshold12;

  /// Numéros de série des bouteilles pleines présentes au comptoir.
  final Set<String> fullSerials;

  SiteStock({
    required this.full6,
    required this.full12,
    required this.empty6,
    required this.empty12,
    required this.capacity6,
    required this.capacity12,
    required this.threshold6,
    required this.threshold12,
    Set<String>? fullSerials,
  }) : fullSerials = fullSerials ?? <String>{};

  int full(BottleFormat f) => f == BottleFormat.kg6 ? full6 : full12;
  int empty(BottleFormat f) => f == BottleFormat.kg6 ? empty6 : empty12;
  int capacity(BottleFormat f) =>
      f == BottleFormat.kg6 ? capacity6 : capacity12;
  int threshold(BottleFormat f) =>
      f == BottleFormat.kg6 ? threshold6 : threshold12;
  bool low(BottleFormat f) => full(f) < threshold(f);

  void addFull(BottleFormat f, int n) {
    if (f == BottleFormat.kg6) {
      full6 += n;
    } else {
      full12 += n;
    }
  }

  void addEmpty(BottleFormat f, int n) {
    if (f == BottleFormat.kg6) {
      empty6 += n;
    } else {
      empty12 += n;
    }
  }

  Map<String, dynamic> toJson() => {
        'full6': full6,
        'full12': full12,
        'empty6': empty6,
        'empty12': empty12,
        'capacity6': capacity6,
        'capacity12': capacity12,
        'threshold6': threshold6,
        'threshold12': threshold12,
        'fullSerials': fullSerials.toList(),
      };

  factory SiteStock.fromJson(Map<String, dynamic> j) => SiteStock(
        full6: j['full6'] as int,
        full12: j['full12'] as int,
        empty6: j['empty6'] as int,
        empty12: j['empty12'] as int,
        capacity6: j['capacity6'] as int,
        capacity12: j['capacity12'] as int,
        threshold6: j['threshold6'] as int,
        threshold12: j['threshold12'] as int,
        fullSerials:
            (j['fullSerials'] as List<dynamic>).map((e) => e as String).toSet(),
      );
}

enum EquipmentKind { fixed, accessory }

/// Matériel du point de vente (balance, extincteur…) et accessoires vendus.
class Equipment {
  final String id;
  final String name;
  final String detail;
  final EquipmentKind kind;
  int quantity;
  final int threshold;
  bool ok;
  final String icon; // clé d'icône (voir equipmentIcon)

  Equipment({
    required this.id,
    required this.name,
    required this.detail,
    required this.kind,
    required this.quantity,
    required this.threshold,
    required this.ok,
    required this.icon,
  });

  bool get low => kind == EquipmentKind.accessory && quantity < threshold;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'detail': detail,
        'kind': kind.name,
        'quantity': quantity,
        'threshold': threshold,
        'ok': ok,
        'icon': icon,
      };

  factory Equipment.fromJson(Map<String, dynamic> j) => Equipment(
        id: j['id'] as String,
        name: j['name'] as String,
        detail: j['detail'] as String,
        kind: EquipmentKind.values.byName(j['kind'] as String),
        quantity: j['quantity'] as int,
        threshold: j['threshold'] as int,
        ok: j['ok'] as bool,
        icon: j['icon'] as String,
      );
}

/// Réassort envoyé par un dépôt vers un point de vente.
class Restock {
  final String ref;
  final String from;
  final String driver;
  final BottleFormat format;
  final List<String> expected;
  final Set<String> scanned;
  bool closed;

  Restock({
    required this.ref,
    required this.from,
    required this.driver,
    required this.format,
    required this.expected,
    Set<String>? scanned,
    this.closed = false,
  }) : scanned = scanned ?? <String>{};
}

class ChatMessage {
  final String text;
  final bool mine;
  final String time;
  final String? author;
  const ChatMessage(this.text,
      {required this.mine, required this.time, this.author});
}

/// Nature d'une notification. Le nom (`name`) est aussi celui envoyé par le
/// serveur dans la colonne `notifications.kind`.
enum NotifKind {
  // Client
  orderQueued,
  orderConfirmed,
  orderAssigned,
  orderPrepared,
  orderOnTheWay,
  orderDelivered,
  orderClosed,
  orderCancelled,
  orderFailed,
  paymentReceived,
  // Livreur
  courseAssigned,
  courseCancelled,
  courseDone,
  courseFailed,
  // Vendeur
  saleRejected,
  saleDone,
  lowStock,
  restockOnTheWay,
  restockReceived,
  restockRequested,
  equipmentReported,
  dayClosed,
  stockGap,
  siteOrder,
  // Tous
  message,
  syncDone,
  offline,
  info,
}

/// Notification affichée dans le centre de notifications de l'application.
class AppNotification {
  AppNotification({
    required this.id,
    required this.kind,
    required this.title,
    required this.body,
    required this.at,
    this.ref,
    this.read = false,
  });

  /// `srv-<n>` pour une notification venue du serveur (évite les doublons).
  final String id;
  final NotifKind kind;
  final String title;
  final String body;
  final DateTime at;

  /// Commande, course, bon de réassort ou vente concerné.
  final String? ref;
  bool read;

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'title': title,
        'body': body,
        'at': at.toIso8601String(),
        'ref': ref,
        'read': read,
      };

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: j['id'] as String,
        kind: _kindByName(j['kind'] as String?),
        title: j['title'] as String,
        body: (j['body'] as String?) ?? '',
        at: DateTime.parse(j['at'] as String),
        ref: j['ref'] as String?,
        read: j['read'] as bool? ?? false,
      );

  /// Ligne de la table `notifications` du back-office.
  factory AppNotification.fromServer(Map<String, dynamic> j) => AppNotification(
        id: 'srv-${j['id']}',
        kind: _kindByName(j['kind'] as String?),
        title: j['title'] as String,
        body: (j['body'] as String?) ?? '',
        at: DateTime.parse((j['created_at'] ?? j['at']) as String).toLocal(),
        ref: j['ref'] as String?,
        read: j['read_at'] != null,
      );

  static NotifKind _kindByName(String? n) =>
      NotifKind.values.asNameMap()[n] ?? NotifKind.info;
}

/// Action en attente d'envoi au back-office (file hors ligne).
class PendingAction {
  final String id;
  final String
      type; // 'sale' | 'order' | 'cancel' | 'confirm' | 'restock' | 'delivery' | 'complaint'
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  int attempts;

  /// Référence donnée par le serveur à l'acceptation (non enregistrée).
  String? serverRef;

  PendingAction({
    required this.id,
    required this.type,
    required this.payload,
    required this.createdAt,
    this.attempts = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'payload': payload,
        'createdAt': createdAt.toIso8601String(),
        'attempts': attempts,
      };

  factory PendingAction.fromJson(Map<String, dynamic> j) => PendingAction(
        id: j['id'] as String,
        type: j['type'] as String,
        payload: Map<String, dynamic>.from(j['payload'] as Map),
        createdAt: DateTime.parse(j['createdAt'] as String),
        attempts: (j['attempts'] as num?)?.toInt() ?? 0,
      );
}

/// Code de bouteille attendu : BLU-12K-004587 ou BLU-06K-001377.
final bottleCodeRegExp = RegExp(r'^BLU-(06K|12K)-\d{6}$');

BottleFormat? formatFromCode(String code) {
  final m = bottleCodeRegExp.firstMatch(code.trim().toUpperCase());
  if (m == null) return null;
  return BottleFormatX.fromCode(m.group(1)!);
}
