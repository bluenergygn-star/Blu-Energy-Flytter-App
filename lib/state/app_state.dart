import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/mock_data.dart';
import '../data/models.dart';

/// État global de l'application : session, données des trois espaces,
/// file d'envoi hors ligne et synchronisation automatique.
class AppState extends ChangeNotifier {
  AppState(this.store, this.api);

  final LocalStore store;
  final ApiClient api;

  UserSession? session;

  // Réseau et synchronisation -----------------------------------------
  bool _networkUp = true;

  /// Permet de simuler une coupure de réseau (démonstration et tests terrain).
  bool simulateOffline = false;
  bool syncing = false;
  DateTime? lastSync;
  List<PendingAction> queue = [];
  StreamSubscription<List<ConnectivityResult>>? _connSub;
  Timer? _retryTimer;

  bool get online => _networkUp && !simulateOffline;
  int get pendingCount => queue.length;

  // Données client ---------------------------------------------------
  List<Depot> depots = List.of(MockData.depots);
  List<GasOrder> orders = [];

  // Données livreur ---------------------------------------------------
  List<Course> courses = MockData.courses();

  // Données vendeur ---------------------------------------------------
  SiteStock stock = MockData.vendorStock();
  List<Equipment> equipment = MockData.vendorEquipment();
  List<Sale> sales = [];
  Restock? restock = MockData.vendorRestock();

  final _rnd = Random();

  // ------------------------------------------------------------------
  Future<void> init() async {
    session = store.readSession();
    api.token = session?.token;
    api.refreshToken = session?.refreshToken;
    api.onTokens = (access, refresh) {
      final s = session;
      if (s == null) return;
      session = s.withTokens(access, refresh);
      store.writeSession(session);
    };
    queue = store.readQueue();
    orders = store.readOrders();
    sales = store.readSales();
    stock = store.readStock() ?? MockData.vendorStock();
    final eq = store.readEquipment();
    if (eq.isNotEmpty) equipment = eq;
    if (!api.isDemo) {
      // Données réelles : rien de fictif, tout vient du back-office.
      courses = [];
      restock = null;
      if (store.readStock() == null) {
        stock = SiteStock(
            full6: 0, full12: 0, empty6: 0, empty12: 0,
            capacity6: 25, capacity12: 28, threshold6: 5, threshold12: 6);
      }
      if (eq.isEmpty) equipment = [];
    } else if (session?.role == Role.vendor && sales.isEmpty) {
      sales = MockData.vendorSalesSeed(session!.siteId ?? 'taouyah', session!.phone);
    }

    final conn = Connectivity();
    try {
      _networkUp = _hasNetwork(await conn.checkConnectivity());
    } catch (_) {
      _networkUp = true;
    }
    _connSub = conn.onConnectivityChanged.listen((r) {
      final was = online;
      _networkUp = _hasNetwork(r);
      notifyListeners();
      if (!was && online) {
        flush();
      } else if (was && !online) {
        api.heartbeat(online: false, pending: pendingCount);
      }
    });
    // Nouvel essai régulier : le réseau peut revenir sans changer d'interface.
    _retryTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      flush();
      if (online && session != null) api.heartbeat(online: true, pending: pendingCount);
    });
    notifyListeners();
    unawaited(flush().then((_) => refreshFromServer()));
  }

  bool _hasNetwork(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);

  @override
  void dispose() {
    _connSub?.cancel();
    _retryTimer?.cancel();
    super.dispose();
  }

  String newId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${_rnd.nextInt(99999)}';

  // Connexion ----------------------------------------------------------
  Future<void> requestOtp(String phone) => api.requestOtp(phone);

  Future<void> verifyOtp(String phone, String code) async {
    final s = await api.verifyOtp(phone, code);
    session = s;
    api.token = s.token;
    api.refreshToken = s.refreshToken;
    await store.writeSession(s);
    if (!api.isDemo) {
      await refreshFromServer();
    } else if (s.role == Role.vendor && sales.isEmpty) {
      sales = MockData.vendorSalesSeed(s.siteId ?? 'taouyah', s.phone);
      await store.writeSales(sales);
    }
    notifyListeners();
  }

  Future<void> logout() async {
    session = null;
    api.token = null;
    api.refreshToken = null;
    await store.writeSession(null);
    notifyListeners();
  }

  /// Remet les données de démonstration à zéro.
  Future<void> resetDemo() async {
    await store.clearAll();
    session = null;
    queue = [];
    orders = [];
    sales = [];
    stock = MockData.vendorStock();
    equipment = MockData.vendorEquipment();
    restock = MockData.vendorRestock();
    courses = MockData.courses();
    depots = List.of(MockData.depots);
    notifyListeners();
  }

  void setSimulateOffline(bool v) {
    simulateOffline = v;
    notifyListeners();
    if (online) flush();
  }

  // File d'envoi ------------------------------------------------------
  Future<void> _enqueue(String type, Map<String, dynamic> payload, {String? id}) async {
    queue.add(PendingAction(
        id: id ?? newId(type), type: type, payload: payload, createdAt: DateTime.now()));
    await store.writeQueue(queue);
    notifyListeners();
    if (online) unawaited(flush());
  }

  /// Envoie au back-office tout ce qui attend, dans l'ordre des scans.
  Future<void> flush() async {
    if (syncing || !online || queue.isEmpty) return;
    syncing = true;
    notifyListeners();
    try {
      while (queue.isNotEmpty && online) {
        final action = queue.first;
        String? refusal;
        try {
          refusal = await api.push(action);
        } catch (_) {
          action.attempts++;
          await store.writeQueue(queue);
          break; // réseau instable : on réessaiera plus tard
        }
        queue.removeAt(0);
        _applySynced(action, refusal);
        await store.writeQueue(queue);
      }
      if (queue.isEmpty) lastSync = DateTime.now();
      await store.writeSales(sales);
      await store.writeOrders(orders);
    } finally {
      syncing = false;
      notifyListeners();
    }
    if (online && session != null) {
      unawaited(api.heartbeat(online: true, pending: pendingCount));
    }
  }

  // Données du back-office ----------------------------------------------
  /// Recharge depuis Supabase le stock, le matériel, les courses ou les
  /// commandes selon le rôle. Ne remplace jamais une donnée locale encore
  /// en attente d'envoi.
  Future<void> refreshFromServer() async {
    if (api.isDemo || !online) return;
    try {
      final sites = await api.sites();
      if (sites.isNotEmpty) depots = sites.map(_depotFromJson).toList();
      if (session == null) {
        notifyListeners();
        return;
      }
      final ws = await api.workspace();
      if (ws == null) return;
      switch (session!.role) {
        case Role.vendor:
          _applyVendorWorkspace(ws);
        case Role.driver:
          _applyDriverWorkspace(ws);
        case Role.client:
          _applyClientWorkspace(ws);
      }
      await store.writeStock(stock);
      await store.writeEquipment(equipment);
      await store.writeOrders(orders);
      notifyListeners();
    } catch (_) {
      // réseau instable : on garde les données locales
    }
  }

  static const _kipeLat = 9.6412, _kipeLng = -13.6290;

  Depot _depotFromJson(Map<String, dynamic> j) {
    final lat = (j['lat'] as num?)?.toDouble() ?? _kipeLat;
    final lng = (j['lng'] as num?)?.toDouble() ?? _kipeLng;
    return Depot(
      id: j['code'] as String,
      name: j['name'] as String,
      isRelay: j['kind'] == 'relais',
      address: (j['address'] as String?) ?? '',
      distanceKm: double.parse(distanceKm(_kipeLat, _kipeLng, lat, lng).toStringAsFixed(1)),
      stock6: (j['full_6'] as num?)?.toInt() ?? 0,
      stock12: (j['full_12'] as num?)?.toInt() ?? 0,
      closes: (j['closes_at'] as String?) ?? '20h',
      open: (j['is_open'] as bool?) ?? true,
      // carte stylisée : Conakry ramenée à un carré 0..1
      mapX: ((lng + 13.73) / 0.16).clamp(0.05, 0.95).toDouble(),
      mapY: (1 - (lat - 9.50) / 0.20).clamp(0.08, 0.92).toDouble(),
    );
  }

  void _applyVendorWorkspace(Map<String, dynamic> ws) {
    final st = (ws['stock'] as Map?)?.cast<String, dynamic>();
    final site = (ws['site'] as Map?)?.cast<String, dynamic>();
    final hasPendingStock = queue.any((a) => a.type == 'sale' || a.type == 'restock');
    if (st != null && site != null && !hasPendingStock) {
      stock = SiteStock(
        full6: (st['full_6'] as num).toInt(),
        full12: (st['full_12'] as num).toInt(),
        empty6: (st['empty_6'] as num).toInt(),
        empty12: (st['empty_12'] as num).toInt(),
        capacity6: (site['capacity_6'] as num).toInt(),
        capacity12: (site['capacity_12'] as num).toInt(),
        threshold6: (site['threshold_6'] as num).toInt(),
        threshold12: (site['threshold_12'] as num).toInt(),
        fullSerials: ((ws['full_serials'] as List?) ?? const []).map((e) => e as String).toSet(),
      );
    }
    final eq = (ws['equipment'] as List?) ?? const [];
    if (eq.isNotEmpty && !hasPendingStock) {
      equipment = eq.map((e) {
        final m = (e as Map).cast<String, dynamic>();
        final code = m['code'] as String;
        return Equipment(
          id: code,
          name: m['name'] as String,
          detail: (m['detail'] as String?) ?? '',
          kind: m['kind'] == 'fixe' ? EquipmentKind.fixed : EquipmentKind.accessory,
          quantity: (m['quantity'] as num).toInt(),
          threshold: (m['threshold'] as num).toInt(),
          ok: m['ok'] as bool,
          icon: switch (code) {
            'balance' => 'scale',
            'extincteur' => 'shield',
            'presentoir' => 'store',
            'detendeur' => 'build',
            _ => 'tag',
          },
        );
      }).toList();
    }
    final rs = (ws['restocks'] as List?) ?? const [];
    if (rs.isEmpty) {
      if (!queue.any((a) => a.type == 'restock')) restock = null;
    } else {
      final r = (rs.first as Map).cast<String, dynamic>();
      final ref = r['ref'] as String;
      if (restock?.ref != ref) {
        restock = Restock(
          ref: ref,
          from: (r['from'] as String?) ?? 'Dépôt',
          driver: (r['driver'] as String?) ?? '',
          format: r['format'] == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12,
          expected: ((r['expected'] as List?) ?? const []).map((e) => e as String).toList(),
        );
      }
    }
  }

  static PaymentMethod _payment(String? p) => switch (p) {
        'orange_money' => PaymentMethod.orangeMoney,
        'momo' => PaymentMethod.momo,
        'portefeuille' => PaymentMethod.wallet,
        _ => PaymentMethod.cash,
      };

  void _applyDriverWorkspace(Map<String, dynamic> ws) {
    final list = (ws['courses'] as List?) ?? const [];
    final byRef = {for (final c in courses) c.ref: c};
    final fresh = <Course>[];
    for (final e in list) {
      final m = (e as Map).cast<String, dynamic>();
      final ref = m['ref'] as String;
      final local = byRef[ref];
      if (local != null && local.status != 'ready' && local.status != 'toPrepare') {
        fresh.add(local); // course déjà commencée sur le téléphone
        continue;
      }
      final since = DateTime.tryParse((m['client_since'] as String?) ?? '');
      final months = since == null ? 0 : (DateTime.now().difference(since).inDays / 30).round();
      fresh.add(Course(
        ref: ref,
        clientName: (m['client'] as String?) ?? 'Client',
        clientSince: months >= 12 ? '${months ~/ 12} an(s)' : '$months mois',
        clientOrders: (m['client_orders'] as num?)?.toInt() ?? 0,
        area: (m['area'] as String?) ?? '',
        landmark: (m['landmark'] as String?) ?? '',
        note: (m['note'] as String?) ?? '',
        format: m['format'] == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12,
        slot: (m['slot'] as String?) ?? '',
        payment: _payment(m['payment'] as String?),
        status: m['bottle'] == null ? 'toPrepare' : 'ready',
        bottleCode: m['bottle'] as String?,
      ));
    }
    // les courses terminées localement restent visibles dans l'onglet « Terminées »
    for (final c in courses) {
      if ((c.status == 'done' || c.status == 'failed') && !fresh.any((f) => f.ref == c.ref)) fresh.add(c);
    }
    courses = fresh;
  }

  static OrderStatus _orderStatus(String? s) => switch (s) {
        'affectee' => OrderStatus.assigned,
        'preparee' => OrderStatus.prepared,
        'en_route' => OrderStatus.onTheWay,
        'livree' => OrderStatus.delivered,
        'cloturee' => OrderStatus.closed,
        'echec' => OrderStatus.failed,
        _ => OrderStatus.received,
      };

  void _applyClientWorkspace(Map<String, dynamic> ws) {
    final list = (ws['orders'] as List?) ?? const [];
    final pending = orders.where((o) => o.sync == SyncStatus.pending).toList();
    final server = <GasOrder>[];
    for (final e in list.reversed) {
      final m = (e as Map).cast<String, dynamic>();
      final local = orders.where((o) => 'order-${o.ref}' == m['client_ref']).toList();
      server.add(GasOrder(
        ref: local.isNotEmpty ? local.first.ref : m['ref'] as String,
        format: m['format'] == 'kg6' ? BottleFormat.kg6 : BottleFormat.kg12,
        address: (m['address_text'] as String?) ?? '',
        landmark: (m['landmark'] as String?) ?? '',
        slot: (m['slot'] as String?) ?? '',
        payment: _payment(m['payment'] as String?),
        createdAt: DateTime.tryParse((m['created_at'] as String?) ?? '') ?? DateTime.now(),
        status: _orderStatus(m['status'] as String?),
        sync: SyncStatus.synced,
        driverName: m['driver_id'] == null ? null : 'Votre livreur',
        bottleCode: m['bottle_serial'] as String?,
        weighed: (m['weighed_kg'] as num?)?.toDouble(),
      ));
    }
    orders = [...server, ...pending.where((p) => !server.any((s) => s.ref == p.ref))];
  }

  void _applySynced(PendingAction a, String? refusal) {
    final now = DateTime.now();
    if (a.type == 'sale') {
      for (final s in sales) {
        if (s.id == a.id) {
          s.syncedAt = now;
          s.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
          s.rejectReason = refusal;
        }
      }
    } else if (a.type == 'order') {
      for (final o in orders) {
        if (o.ref == a.payload['ref']) {
          o.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
        }
      }
    }
  }

  // ================= ESPACE CLIENT ===================================
  GasOrder? get activeOrder {
    for (final o in orders.reversed) {
      if (o.status != OrderStatus.closed && o.status != OrderStatus.failed) return o;
    }
    return null;
  }

  Future<GasOrder> placeOrder({
    required BottleFormat format,
    required String address,
    required String landmark,
    required String slot,
    required PaymentMethod payment,
  }) async {
    final ref = 'BLU-0${400 + orders.length + 12 + _rnd.nextInt(80)}';
    final o = GasOrder(
      ref: ref,
      format: format,
      address: address,
      landmark: landmark,
      slot: slot,
      payment: payment,
      createdAt: DateTime.now(),
    );
    orders.add(o);
    await store.writeOrders(orders);
    await _enqueue('order', {...o.toJson(), 'phone': session?.phone}, id: 'order-$ref');
    return o;
  }

  /// Démonstration : fait avancer la commande d'une étape (le vrai statut
  /// arrive du dashboard par notification).
  void advanceOrderDemo(GasOrder o) {
    final next = switch (o.status) {
      OrderStatus.received => OrderStatus.prepared,
      OrderStatus.assigned => OrderStatus.prepared,
      OrderStatus.prepared => OrderStatus.onTheWay,
      OrderStatus.onTheWay => OrderStatus.delivered,
      _ => o.status,
    };
    o.status = next;
    o.driverName ??= 'Mamadou Diallo';
    if (next == OrderStatus.prepared) o.bottleCode = 'BLU-12K-004587';
    if (next == OrderStatus.delivered) o.weighed = o.format.weight;
    store.writeOrders(orders);
    notifyListeners();
  }

  void confirmDelivery(GasOrder o) {
    o.status = OrderStatus.closed;
    store.writeOrders(orders);
    notifyListeners();
  }

  // ================= ESPACE LIVREUR ==================================
  int get deliveredToday => 7 + courses.where((c) => c.status == 'done').length;
  int get coursesTodo => courses.where((c) => c.status != 'done' && c.status != 'failed').length;

  void courseBottleScanned(Course c, String code) {
    c.bottleCode = code;
    c.status = 'inProgress';
    notifyListeners();
  }

  void courseWeighed(Course c, double w) {
    c.weight = w;
    notifyListeners();
  }

  Future<void> closeCourse(Course c, {String? emptyCode}) async {
    c.returnedEmpty = emptyCode;
    c.receiptSent = true;
    c.status = 'done';
    notifyListeners();
    await _enqueue('delivery', {
      'ref': c.ref,
      'bottle': c.bottleCode,
      'weight': c.weight,
      'safety': c.safety,
      'payment': c.payment.name,
      'empty': emptyCode,
      'at': DateTime.now().toIso8601String(),
    }, id: 'delivery-${c.ref}');
  }

  void failCourse(Course c, String reason) {
    c.status = 'failed';
    notifyListeners();
    _enqueue('delivery', {'ref': c.ref, 'failed': reason}, id: 'fail-${c.ref}');
  }

  Course? nextCourse(Course current) {
    for (final c in courses) {
      if (c != current && c.status != 'done' && c.status != 'failed') return c;
    }
    return null;
  }

  // ================= ESPACE VENDEUR ==================================
  String get siteId => session?.siteId ?? 'taouyah';

  Depot get site => depots.firstWhere((d) => d.id == siteId, orElse: () => depots[1]);

  List<Sale> get salesToday {
    final now = DateTime.now();
    return sales
        .where((s) =>
            s.scannedAt.year == now.year &&
            s.scannedAt.month == now.month &&
            s.scannedAt.day == now.day)
        .toList()
      ..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
  }

  int get pendingSales => sales.where((s) => s.sync == SyncStatus.pending).length;

  int get revenueToday => salesToday
      .where((s) => s.sync != SyncStatus.rejected)
      .fold(0, (sum, s) => sum + s.amount);

  int revenueBy(bool Function(PaymentMethod) test) => salesToday
      .where((s) => s.sync != SyncStatus.rejected && test(s.payment))
      .fold(0, (sum, s) => sum + s.amount);

  int get emptiesToday => salesToday.where((s) => s.type == SaleType.exchange).length;

  /// Vérifie une bouteille scannée avant la vente.
  /// Retourne un message d'erreur bloquant, ou null si la vente est possible.
  String? checkSaleBottle(String code) {
    final c = code.trim().toUpperCase();
    final f = formatFromCode(c);
    if (f == null) return 'Ce QR n\'est pas une collerette blue energy.';
    if (sales.any((s) => s.bottleCode == c && s.sync != SyncStatus.rejected)) {
      return 'Cette bouteille a déjà été vendue.';
    }
    if (stock.full(f) <= 0) return 'Plus de bouteille ${f.label} pleine en stock.';
    return null;
  }

  /// La bouteille n'est pas connue du stock du site : vente possible,
  /// mais contrôlée par le dashboard à la synchronisation.
  bool isUnknownForSite(String code) => !stock.fullSerials.contains(code.trim().toUpperCase());

  /// Enregistre la vente sur le téléphone puis la met en file d'envoi.
  Future<Sale> recordSale({
    required String bottleCode,
    required SaleType type,
    required PaymentMethod payment,
    String? emptyReturned,
    String? customerPhone,
  }) async {
    final code = bottleCode.trim().toUpperCase();
    final f = formatFromCode(code)!;
    final amount = type == SaleType.exchange ? f.price : f.price + f.deposit;
    final sale = Sale(
      id: newId('sale'),
      bottleCode: code,
      format: f,
      type: type,
      payment: payment,
      amount: amount,
      emptyReturned: emptyReturned,
      customerPhone: customerPhone,
      siteId: siteId,
      vendorPhone: session?.phone ?? '',
      scannedAt: DateTime.now(),
    );
    sales.add(sale);
    // Stock local mis à jour tout de suite, même hors ligne.
    stock.addFull(f, -1);
    stock.fullSerials.remove(code);
    if (type == SaleType.exchange) stock.addEmpty(f, 1);
    await store.writeSales(sales);
    await store.writeStock(stock);
    await _enqueue('sale', sale.toJson(), id: sale.id);
    return sale;
  }

  // Réassort ------------------------------------------------------------
  /// Retourne un message si le scan n'appartient pas au bon de réassort.
  String? scanRestockBottle(String code) {
    final r = restock;
    if (r == null) return 'Aucun réassort en cours.';
    final c = code.trim().toUpperCase();
    if (!r.expected.contains(c)) return 'Bouteille absente du bon ${r.ref}.';
    if (r.scanned.contains(c)) return 'Déjà scannée.';
    r.scanned.add(c);
    notifyListeners();
    return null;
  }

  Future<void> closeRestock() async {
    final r = restock;
    if (r == null) return;
    r.closed = true;
    stock.addFull(r.format, r.scanned.length);
    stock.fullSerials.addAll(r.scanned);
    final emptiesBack = stock.empty(r.format);
    stock.addEmpty(r.format, -emptiesBack);
    await store.writeStock(stock);
    await _enqueue('restock', {
      'ref': r.ref,
      'site': siteId,
      'received': r.scanned.toList(),
      'missing': r.expected.where((e) => !r.scanned.contains(e)).toList(),
      'emptiesReturned': emptiesBack,
      'at': DateTime.now().toIso8601String(),
    }, id: 'restock-${r.ref}');
    restock = null;
    notifyListeners();
  }

  Future<void> requestRestock(BottleFormat f, int qty) => _enqueue(
      'restock', {'request': true, 'site': siteId, 'format': f.name, 'qty': qty});

  Future<void> reportEquipment(Equipment e, String note) async {
    e.ok = false;
    await store.writeEquipment(equipment);
    await _enqueue('restock', {'equipment': e.id, 'site': siteId, 'note': note});
  }

  Future<void> sellAccessory(Equipment e) async {
    if (e.quantity <= 0) return;
    e.quantity--;
    await store.writeEquipment(equipment);
    await _enqueue('sale', {'accessory': e.id, 'site': siteId, 'at': DateTime.now().toIso8601String()});
  }

  Future<void> closeDay() => _enqueue('sale', {
        'closeDay': true,
        'site': siteId,
        'sales': salesToday.length,
        'total': revenueToday,
        'cash': revenueBy((p) => p == PaymentMethod.cash),
        'stock': stock.toJson(),
        'at': DateTime.now().toIso8601String(),
      });
}

/// Rend l'AppState accessible à tous les écrans.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Accès sans abonnement (dans les callbacks).
  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget as AppScope)
          .notifier!;
}
