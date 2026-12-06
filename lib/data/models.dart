/// Modèles de données de l'application blue energy.
/// Les mêmes objets circulent entre l'application, le back-office et le dashboard.
library;

enum Role { client, driver, vendor }

extension RoleLabel on Role {
  String get label => switch (this) {
        Role.client => 'Client',
        Role.driver => 'Livreur',
        Role.vendor => 'Vendeur',
      };
}

enum BottleFormat { kg6, kg12 }

extension BottleFormatX on BottleFormat {
  String get label => this == BottleFormat.kg6 ? '6 kg' : '12,5 kg';
  double get weight => this == BottleFormat.kg6 ? 6.0 : 12.5;

  /// Prix homologué de la recharge (échange).
  int get price => this == BottleFormat.kg6 ? 72000 : 143500;

  /// Consigne d'une première bouteille (compte distinct).
  int get deposit => this == BottleFormat.kg6 ? 150000 : 250000;
  String get code => this == BottleFormat.kg6 ? '06K' : '12K';

  static BottleFormat fromCode(String c) =>
      c == '06K' ? BottleFormat.kg6 : BottleFormat.kg12;
}

enum PaymentMethod { orangeMoney, momo, cash, wallet }

extension PaymentLabel on PaymentMethod {
  String get label => switch (this) {
        PaymentMethod.orangeMoney => 'Orange Money',
        PaymentMethod.momo => 'MTN MoMo',
        PaymentMethod.cash => 'Espèces',
        PaymentMethod.wallet => 'Portefeuille gaz',
      };
  static PaymentMethod fromName(String n) =>
      PaymentMethod.values.firstWhere((p) => p.name == n,
          orElse: () => PaymentMethod.cash);
}

/// Statut d'envoi vers le back-office (mode hors ligne).
enum SyncStatus { pending, synced, rejected }

class UserSession {
  final String phone;
  final String name;
  final Role role;
  final String token;
  final String? refreshToken;

  /// Pour un vendeur : site (dépôt ou point relais) qu'il tient.
  final String? siteId;

  const UserSession({
    required this.phone,
    required this.name,
    required this.role,
    required this.token,
    this.refreshToken,
    this.siteId,
  });

  UserSession withTokens(String access, String refresh) => UserSession(
      phone: phone, name: name, role: role, token: access, refreshToken: refresh, siteId: siteId);

  Map<String, dynamic> toJson() => {
        'phone': phone,
        'name': name,
        'role': role.name,
        'token': token,
        'refreshToken': refreshToken,
        'siteId': siteId,
      };

  factory UserSession.fromJson(Map<String, dynamic> j) => UserSession(
        phone: j['phone'] as String,
        name: j['name'] as String,
        role: Role.values.firstWhere((r) => r.name == j['role'],
            orElse: () => Role.client),
        token: j['token'] as String,
        refreshToken: j['refreshToken'] as String?,
        siteId: j['siteId'] as String?,
      );
}

class Depot {
  final String id;
  final String name;
  final bool isRelay;
  final String address;
  final double distanceKm;
  final int stock6;
  final int stock12;
  final String closes;
  final bool open;

  /// Position relative sur la carte stylisée (0..1).
  final double mapX;
  final double mapY;

  const Depot({
    required this.id,
    required this.name,
    required this.isRelay,
    required this.address,
    required this.distanceKm,
    required this.stock6,
    required this.stock12,
    required this.closes,
    required this.open,
    required this.mapX,
    required this.mapY,
  });

  Depot copyWith({int? stock6, int? stock12}) => Depot(
        id: id,
        name: name,
        isRelay: isRelay,
        address: address,
        distanceKm: distanceKm,
        stock6: stock6 ?? this.stock6,
        stock12: stock12 ?? this.stock12,
        closes: closes,
        open: open,
        mapX: mapX,
        mapY: mapY,
      );
}

enum OrderStatus { received, assigned, prepared, onTheWay, delivered, closed, failed }

extension OrderStatusLabel on OrderStatus {
  String get label => switch (this) {
        OrderStatus.received => 'Reçue',
        OrderStatus.assigned => 'Affectée',
        OrderStatus.prepared => 'Préparée',
        OrderStatus.onTheWay => 'En route',
        OrderStatus.delivered => 'Livrée',
        OrderStatus.closed => 'Clôturée',
        OrderStatus.failed => 'Échec',
      };
}

class GasOrder {
  final String ref;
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

  GasOrder({
    required this.ref,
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
  });

  int get total => format.price;

  Map<String, dynamic> toJson() => {
        'ref': ref,
        'format': format.name,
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
      };

  factory GasOrder.fromJson(Map<String, dynamic> j) => GasOrder(
        ref: j['ref'] as String,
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
  String status; // 'ready' | 'toPrepare' | 'inProgress' | 'done' | 'failed'
  String? bottleCode;
  double? weight;
  Map<String, bool> safety;
  String? returnedEmpty;
  bool receiptSent;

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
    this.bottleCode,
    this.weight,
    Map<String, bool>? safety,
    this.returnedEmpty,
    this.receiptSent = false,
  }) : safety = safety ?? {'Détendeur': true, 'Tuyau': true, 'Joint': true};

  int get amount => format.price;
}

/// Bouteille suivie individuellement (module parc).
class Bottle {
  final String serial;
  final BottleFormat format;
  final String requalified;
  final String nextRequalification;
  final double lastWeight;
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
}

enum SaleType { exchange, firstBottle }

extension SaleTypeLabel on SaleType {
  String get label =>
      this == SaleType.exchange ? 'Échange' : '1re bouteille + consigne';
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
  int capacity(BottleFormat f) => f == BottleFormat.kg6 ? capacity6 : capacity12;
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
  const ChatMessage(this.text, {required this.mine, required this.time, this.author});
}

/// Action en attente d'envoi au back-office (file hors ligne).
class PendingAction {
  final String id;
  final String type; // 'sale' | 'order' | 'restock' | 'delivery'
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  int attempts;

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
