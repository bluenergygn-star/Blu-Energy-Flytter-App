import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../core/format.dart';
import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import '../data/push_service.dart';

/// État global de l'application : session, données des trois espaces,
/// file d'envoi hors ligne et synchronisation automatique.
class AppState extends ChangeNotifier {
  AppState(this.store, this.api, {PushService? push}) : push = push ?? PushService();

  final LocalStore store;
  final ApiClient api;
  final PushService push;

  UserSession? session;

  // Notifications -------------------------------------------------------
  List<AppNotification> notifications = [];
  final _notifController = StreamController<AppNotification>.broadcast();
  int _demoEvent = 0;
  int _siteDemo = 0;
  bool _hadOfflineWork = false;

  /// Nouvelles notifications à montrer en bannière (l'écran décide : bannière ou système).
  Stream<AppNotification> get notificationStream => _notifController.stream;
  int get unreadCount => notifications.where((n) => !n.read).length;
  String? get _owner => session?.phone;

  /// La présentation (onboarding) n'est montrée qu'au tout premier lancement.
  bool onboardingDone = false;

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

  /// Commandes de clients rattachées au site du vendeur.
  List<SiteOrder> siteOrders = [];

  final _rnd = Random();

  // ------------------------------------------------------------------
  Future<void> init() async {
    session = store.readSession();
    // Un compte déjà connecté a forcément passé la présentation.
    onboardingDone = store.onboardingDone || session != null;
    api.token = session?.token;
    queue = store.readQueue();
    orders = store.readOrders();
    sales = store.readSales();
    stock = store.readStock() ?? MockData.vendorStock();
    final eq = store.readEquipment();
    if (eq.isNotEmpty) equipment = eq;
    if (session?.role == Role.vendor && sales.isEmpty) {
      sales = MockData.vendorSalesSeed(session!.siteId ?? 'taouyah', session!.phone);
    }
    siteOrders = store.readSiteOrders();
    if (session?.role == Role.vendor && siteOrders.isEmpty && api.isDemo) {
      siteOrders = [...MockData.typedSiteOrders(), ...MockData.siteOrders()];
    }
    if (session?.role == Role.client && orders.isEmpty && api.isDemo) {
      orders = MockData.pastRefills();
    }
    applyStoredHours();

    if (session != null) {
      notifications = store.readNotifications(session!.phone);
      await _seedWelcome();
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
      if (was && !online) _onWentOffline();
      if (!was && online) {
        flush();
        pullNotifications();
        refreshSiteOrders();
        refreshOrders();
        refreshSites();
      }
    });
    // Nouvel essai régulier : le réseau peut revenir sans changer d'interface.
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      flush();
      pullNotifications();
      refreshSiteOrders();
      refreshOrders();
      refreshSites();
      _refreshOpenStatus();
    });
    notifyListeners();
    unawaited(refreshSites());
    unawaited(flush());
    unawaited(pullNotifications());
    unawaited(refreshSiteOrders());
    unawaited(refreshOrders());
  }

  void _onWentOffline() {
    if (session == null) return;
    notify(NotifKind.offline, 'Vous êtes hors ligne',
        'Vous pouvez continuer à travailler : tout est gardé sur le téléphone et envoyé au retour du réseau.',
        silent: true);
  }

  bool _hasNetwork(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);

  @override
  void dispose() {
    _connSub?.cancel();
    _retryTimer?.cancel();
    _notifController.close();
    super.dispose();
  }

  // ================= NOTIFICATIONS ===================================
  /// Ajoute une notification au centre de notifications.
  ///  - [silent] : simple trace d'une action de l'utilisateur (déjà lue, sans bannière).
  ///  - [banner] : false pour la garder non lue sans l'afficher en bannière.
  void notify(NotifKind kind, String title, String body,
      {String? ref, bool silent = false, bool banner = true}) {
    if (_owner == null) return;
    _addNotification(
      AppNotification(
          id: newId('n'), kind: kind, title: title, body: body, at: DateTime.now(), ref: ref, read: silent),
      banner: banner && !silent,
    );
  }

  void _addNotification(AppNotification n, {bool banner = true}) {
    notifications.insert(0, n);
    if (notifications.length > 100) notifications.removeRange(100, notifications.length);
    final owner = _owner;
    if (owner != null) unawaited(store.writeNotifications(owner, notifications));
    if (banner && !n.read && !_notifController.isClosed) _notifController.add(n);
    notifyListeners();
  }

  void _persistNotifications() {
    final owner = _owner;
    if (owner != null) unawaited(store.writeNotifications(owner, notifications));
  }

  void markRead(AppNotification n) {
    if (n.read) return;
    n.read = true;
    _persistNotifications();
    notifyListeners();
    unawaited(_tell(() => api.markNotificationsRead([n.id])));
  }

  void markAllRead() {
    final unread = notifications.where((n) => !n.read).toList();
    if (unread.isEmpty) return;
    for (final n in unread) {
      n.read = true;
    }
    _persistNotifications();
    notifyListeners();
    unawaited(_tell(() => api.markNotificationsRead(unread.map((n) => n.id).toList())));
  }

  void removeNotification(AppNotification n) {
    notifications.remove(n);
    _persistNotifications();
    notifyListeners();
  }

  void clearNotifications() {
    notifications.clear();
    _persistNotifications();
    notifyListeners();
  }

  /// Un échec réseau ne doit jamais gêner l'utilisateur.
  Future<void> _tell(Future<void> Function() f) async {
    try {
      await f();
    } catch (_) {}
  }

  /// Récupère les notifications créées par le back-office (commande affectée,
  /// réassort en route, vente refusée, stock bas…). Sans effet en démonstration.
  Future<void> pullNotifications() async {
    final owner = _owner;
    if (owner == null || api.isDemo || !online) return;
    try {
      final fresh = await api.fetchNotifications(since: store.readNotifCursor(owner));
      if (fresh.isEmpty) return;
      fresh.sort((a, b) => a.at.compareTo(b.at));
      for (final n in fresh) {
        if (notifications.any((x) => x.id == n.id)) continue;
        _addNotification(n, banner: !n.read);
      }
      await store.writeNotifCursor(owner, fresh.last.at.toUtc().toIso8601String());
    } catch (_) {
      // réseau instable : nouvel essai au prochain passage
    }
  }

  /// Premier lancement d'un compte : explique ce qui sera notifié.
  Future<void> _seedWelcome() async {
    final s = session;
    if (s == null || store.welcomed(s.phone)) return;
    await store.setWelcomed(s.phone);
    switch (s.role) {
      case Role.client:
        notify(NotifKind.info, 'Bienvenue sur blue energy',
            'Vous serez prévenu ici à chaque étape : commande confirmée, livreur affecté, bouteille préparée, livraison.',
            banner: false);
      case Role.driver:
        if (!api.isDemo) break;
        final todo = coursesTodo;
        if (todo > 0) {
          final first = courses.firstWhere((c) => c.status != 'done' && c.status != 'failed');
          notify(NotifKind.courseAssigned, '$todo course${todo > 1 ? 's' : ''} vous attendent',
              'Première course : ${first.ref} · ${first.clientName} (${first.area}), créneau ${first.slot}.',
              ref: first.ref, banner: false);
        }
      case Role.vendor:
        if (!api.isDemo) break;
        final r = restock;
        if (r != null) {
          notify(NotifKind.restockOnTheWay, 'Réassort en route',
              '${r.ref} · ${r.expected.length} bouteilles ${r.format.label} depuis ${r.from}.',
              ref: r.ref, banner: false);
        }
        for (final f in BottleFormat.values.where(stock.low)) {
          notify(NotifKind.lowStock, 'Stock bas · ${f.label}',
              '${stock.full(f)} pleine(s) en stock, seuil ${stock.threshold(f)}. Demandez un réassort.',
              banner: false);
        }
    }
  }

  /// Démonstration : fait arriver un événement tel que le dashboard le déclencherait.
  void simulateEvent() {
    final s = session;
    if (s == null) return;
    final step = _demoEvent++ % (s.role == Role.vendor ? 4 : 3);
    switch (s.role) {
      case Role.client:
        final o = activeOrder;
        if (o != null && o.sync != SyncStatus.pending && o.status != OrderStatus.delivered) {
          advanceOrderDemo(o);
        } else {
          notify(NotifKind.info, 'Pensez à votre prochaine bouteille',
              'D\'après vos habitudes, votre bouteille sera bientôt vide. Commandez en deux gestes.');
        }
      case Role.driver:
        if (step == 0) {
          final c = Course(
            ref: 'BLU-0${430 + _rnd.nextInt(60)}',
            clientName: 'Mariama Camara',
            clientSince: '5 mois',
            clientOrders: 6,
            area: 'Matoto',
            landmark: 'Face à l\'école, portail bleu',
            note: '',
            format: BottleFormat.kg12,
            slot: '16h – 18h',
            payment: PaymentMethod.cash,
            status: 'toPrepare',
          );
          courses.add(c);
          notify(NotifKind.courseAssigned, 'Nouvelle course',
              '${c.ref} · ${c.clientName} (${c.area}), créneau ${c.slot}.', ref: c.ref);
        } else if (step == 1) {
          final open = courses.where((c) => c.status == 'toPrepare' || c.status == 'ready');
          if (open.isEmpty) {
            notify(NotifKind.message, 'Message du dispatch', 'Bonne tournée ! Appelez-nous en cas de blocage.');
          } else {
            final c = open.last;
            c.status = 'failed';
            notify(NotifKind.courseCancelled, 'Course annulée',
                '${c.ref} · ${c.clientName} a annulé sa commande. Elle est retirée de votre liste.',
                ref: c.ref);
          }
        } else {
          notify(NotifKind.message, 'Message du dispatch', 'Pensez à scanner la bouteille vide reprise chez le client.');
        }
      case Role.vendor:
        if (step == 3) {
          simulateSiteOrder();
        } else if (step == 0) {
          restock ??= MockData.vendorRestock();
          final r = restock!;
          notify(NotifKind.restockOnTheWay, 'Réassort en route',
              '${r.ref} · ${r.expected.length} bouteilles ${r.format.label} depuis ${r.from}. Scannez-les à l\'arrivée.',
              ref: r.ref);
        } else if (step == 1) {
          notify(NotifKind.saleRejected, 'Vente refusée par le dashboard',
              'BLU-12K-003902 : bouteille bloquée (en attente de requalification). Reprenez-la au client.');
        } else {
          notify(NotifKind.stockGap, 'Écart de stock constaté',
              'La clôture d\'hier montre 2 bouteilles de différence avec le dépôt. Recomptez avant la clôture du jour.');
        }
    }
    notifyListeners();
  }

  String newId(String prefix) =>
      '$prefix-${DateTime.now().millisecondsSinceEpoch}-${_rnd.nextInt(99999)}';

  // Connexion ----------------------------------------------------------
  Future<void> completeOnboarding() async {
    onboardingDone = true;
    notifyListeners();
    await store.writeOnboardingDone(true);
  }

  Future<void> requestOtp(String phone) => api.requestOtp(phone);

  Future<void> verifyOtp(String phone, String code) async {
    final s = await api.verifyOtp(phone, code);
    session = s;
    api.token = s.token;
    await store.writeSession(s);
    if (s.role == Role.vendor && sales.isEmpty) {
      sales = MockData.vendorSalesSeed(s.siteId ?? 'taouyah', s.phone);
      await store.writeSales(sales);
    }
    if (s.role == Role.client && orders.isEmpty && api.isDemo) {
      orders = MockData.pastRefills();
      await store.writeOrders(orders);
    }
    notifications = store.readNotifications(s.phone);
    if (s.role == Role.vendor && siteOrders.isEmpty && api.isDemo) {
      siteOrders = [...MockData.typedSiteOrders(), ...MockData.siteOrders()];
      unawaited(store.writeSiteOrders(siteOrders));
    }
    await _seedWelcome();
    notifyListeners();
    unawaited(push.requestPermission());
    unawaited(pullNotifications());
    unawaited(refreshSiteOrders());
    unawaited(refreshOrders());
  }

  Future<void> logout() async {
    notifications = [];
    session = null;
    api.token = null;
    await store.writeSession(null);
    notifyListeners();
  }

  /// Remet les données de démonstration à zéro.
  Future<void> resetDemo() async {
    await store.clearAll();
    session = null;
    notifications = [];
    _demoEvent = 0;
    _siteDemo = 0;
    onboardingDone = false;
    queue = [];
    orders = [];
    sales = [];
    siteOrders = [];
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
    if (!online) _hadOfflineWork = true;
    await store.writeQueue(queue);
    notifyListeners();
    if (online) unawaited(flush());
  }

  /// Envoie au back-office tout ce qui attend, dans l'ordre des scans.
  Future<void> flush() async {
    if (syncing || !online || queue.isEmpty) return;
    syncing = true;
    notifyListeners();
    var sent = 0;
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
        sent++;
        _applySynced(action, refusal);
        await store.writeQueue(queue);
      }
      if (queue.isEmpty) {
        lastSync = DateTime.now();
        // Ce qui a été fait hors ligne vient d'arriver au dashboard.
        if (_hadOfflineWork && sent > 0) {
          _hadOfflineWork = false;
          notify(NotifKind.syncDone, 'Envois synchronisés',
              '$sent action${sent > 1 ? 's' : ''} gardée${sent > 1 ? 's' : ''} sur le téléphone ${sent > 1 ? 'ont' : 'a'} été envoyée${sent > 1 ? 's' : ''} au dashboard.');
        }
      }
      await store.writeSales(sales);
      await store.writeOrders(orders);
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  void _applySynced(PendingAction a, String? refusal) {
    final now = DateTime.now();
    if (a.type == 'sale') {
      for (final s in sales) {
        if (s.id == a.id) {
          s.syncedAt = now;
          s.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
          s.rejectReason = refusal;
          if (refusal == null) {
            notify(NotifKind.saleDone, 'Vente enregistrée',
                '${s.bottleCode} · ${gnf(s.amount, withUnit: true)} reçue par le dashboard.',
                ref: s.bottleCode, silent: true);
          } else {
            notify(NotifKind.saleRejected, 'Vente refusée par le dashboard',
                '${s.bottleCode} : $refusal', ref: s.bottleCode);
          }
        }
      }
    } else if (a.type == 'order') {
      for (final o in orders) {
        if (o.ref == a.payload['ref']) {
          o.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
          if (refusal == null) {
            notify(NotifKind.orderConfirmed, 'Commande confirmée',
                'Votre commande ${o.ref} (${o.format.label}) est bien reçue. Un livreur va vous être affecté.',
                ref: o.ref);
          } else {
            o.status = OrderStatus.cancelled;
            notify(NotifKind.orderCancelled, 'Commande refusée', '${o.ref} : $refusal', ref: o.ref);
          }
        }
      }
    } else if (a.type == 'cancel' && refusal != null) {
      // Le serveur refuse l'annulation (livreur déjà parti) : on remet l'état d'avant.
      for (final o in orders) {
        if (o.ref == a.payload['ref']) {
          o.status = OrderStatus.values.asNameMap()[a.payload['previous']] ?? OrderStatus.assigned;
          notify(NotifKind.info, 'Annulation impossible', '${o.ref} : $refusal', ref: o.ref);
        }
      }
    } else if (a.type == 'confirm' && refusal != null) {
      // Le dashboard n'a pas validé : la commande repasse « livrée » en attendant le dispatch.
      for (final o in orders) {
        if (o.ref == a.payload['ref'] && o.status == OrderStatus.closed) o.status = OrderStatus.delivered;
      }
      notify(NotifKind.info, 'Bouteille à vérifier', '${a.payload['ref']} : $refusal',
          ref: a.payload['ref'] as String?);
    } else if (a.type == 'delivery' && refusal != null) {
      notify(NotifKind.courseFailed, 'Livraison refusée par le dashboard',
          '${a.payload['ref']} : $refusal', ref: a.payload['ref'] as String?);
    }
  }

  // ================= ESPACE CLIENT ===================================
  GasOrder? get activeOrder {
    for (final o in orders.reversed) {
      if (o.status != OrderStatus.closed &&
          o.status != OrderStatus.failed &&
          o.status != OrderStatus.cancelled) {
        return o;
      }
    }
    return null;
  }

  Future<GasOrder> placeOrder({
    required BottleFormat format,
    required String address,
    required String landmark,
    required String slot,
    required PaymentMethod payment,
    OrderType type = const OrderType(),
    String? siteId,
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
      type: type,
      siteId: type.isPurchase ? siteId : null,
    );
    orders.add(o);
    await store.writeOrders(orders);
    if (!online) {
      notify(NotifKind.orderQueued, 'Commande gardée sur le téléphone',
          '$ref sera envoyée dès le retour du réseau. Vous serez prévenu à sa confirmation.',
          ref: ref);
    }
    await _enqueue('order', {...o.toJson(), ...type.serverJson(), 'site': o.siteId, 'phone': session?.phone},
        id: 'order-$ref');
    return o;
  }

  // Recharges ---------------------------------------------------------
  /// Recharges de gaz faites (livrées, retirées ou confirmées par le scan), de la plus récente
  /// à la plus ancienne. Le matériel acheté ou livré n'est pas une recharge.
  List<GasOrder> get refillsDone => (orders
          .where((o) => o.type.isGas && (o.status == OrderStatus.delivered || o.status == OrderStatus.closed))
          .toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  /// Historique : toutes les commandes passées sauf celle en cours, la plus récente d'abord.
  List<GasOrder> get refillHistory {
    final active = activeOrder;
    return orders.where((o) => o != active).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  GasOrder? get lastRefill => refillsDone.firstOrNull;

  int get refillsSpent => refillsDone.fold(0, (sum, o) => sum + o.total);

  /// Format habituel : celui de la dernière recharge, sinon 12,5 kg.
  BottleFormat get usualFormat => lastRefill?.format ?? BottleFormat.kg12;

  /// Jours entre deux recharges en moyenne (au moins deux recharges).
  int? get refillEveryDays {
    final d = refillsDone;
    if (d.length < 2) return null;
    final span = d.first.createdAt.difference(d.last.createdAt).inMinutes / 1440;
    return (span / (d.length - 1)).round().clamp(1, 365);
  }

  /// Date estimée de la prochaine recharge, d'après les habitudes.
  DateTime? get nextRefillEstimate {
    final every = refillEveryDays, last = lastRefill;
    if (every == null || last == null) return null;
    return last.createdAt.add(Duration(days: every));
  }

  /// Démonstration : fait avancer la commande d'une étape (le vrai statut
  /// arrive du dashboard par notification).
  void advanceOrderDemo(GasOrder o) {
    if (o.type.isPurchase) {
      // Achat au point de vente : pas de livreur. Reçue → prête à retirer → remise au client.
      final next = switch (o.status) {
        OrderStatus.received => OrderStatus.prepared,
        OrderStatus.prepared => OrderStatus.closed,
        _ => o.status,
      };
      if (next == o.status) return;
      if (o.type.isGas && next == OrderStatus.prepared) {
        o.bottleCode = o.format == BottleFormat.kg6 ? 'BLU-06K-001377' : 'BLU-12K-004587';
      }
      onOrderStatus(o, next);
      return;
    }
    var next = switch (o.status) {
      OrderStatus.received => OrderStatus.assigned,
      OrderStatus.assigned => OrderStatus.prepared,
      OrderStatus.prepared => OrderStatus.onTheWay,
      OrderStatus.onTheWay => OrderStatus.delivered,
      _ => o.status,
    };
    if (next == o.status) return;
    // Matériel livré : pas de bouteille à scanner, la commande est close à la remise (comme sur le serveur).
    if (next == OrderStatus.delivered && o.type.isEquipment) next = OrderStatus.closed;
    o.driverName ??= 'Mamadou Diallo';
    if (next == OrderStatus.prepared) {
      o.bottleCode = o.format == BottleFormat.kg6 ? 'BLU-06K-001377' : 'BLU-12K-004587';
    }
    if (next == OrderStatus.delivered && o.type.isGas) o.weighed = o.format.weight;
    onOrderStatus(o, next);
  }

  /// Applique un nouveau statut de commande (reçu du dashboard) et prévient le client.
  void onOrderStatus(GasOrder o, OrderStatus next) {
    o.status = next;
    store.writeOrders(orders);
    switch (next) {
      case OrderStatus.assigned:
        notify(NotifKind.orderAssigned, 'Livreur affecté',
            '${o.driverName ?? 'Un livreur'} va préparer votre commande ${o.ref}.', ref: o.ref);
      case OrderStatus.prepared:
        if (o.type.isPurchase) {
          notify(NotifKind.orderPrepared, 'Commande prête à retirer',
              '${o.type.what(o.format)} vous attend au point de vente. Présentez le numéro ${o.ref}.',
              ref: o.ref);
        } else if (o.type.isEquipment) {
          notify(NotifKind.orderPrepared, 'Matériel préparé',
              '${o.type.what(o.format)} est prêt à partir.', ref: o.ref);
        } else {
          notify(NotifKind.orderPrepared, 'Bouteille préparée',
              'Votre ${o.format.label}${o.bottleCode == null ? '' : ' (${o.bottleCode})'} est prête à partir.',
              ref: o.ref);
        }
      case OrderStatus.onTheWay:
        notify(NotifKind.orderOnTheWay, 'Votre livreur est en route',
            '${o.driverName ?? 'Le livreur'} arrive vers ${hhmm(o.createdAt.add(const Duration(minutes: 90)))}. Gardez votre téléphone près de vous.',
            ref: o.ref);
      case OrderStatus.delivered:
        notify(NotifKind.orderDelivered, 'Livraison effectuée',
            o.type.isGas
                ? 'Bouteille pesée : ${kg(o.weighed ?? o.format.weight)}. Scannez la collerette pour confirmer.'
                : '${o.type.what(o.format)} est livré. Vérifiez la pièce avant de signer.',
            ref: o.ref);
      case OrderStatus.closed:
        notify(NotifKind.orderClosed, 'Merci !',
            'Livraison de ${o.ref} confirmée. Votre reçu vous est envoyé par WhatsApp.',
            ref: o.ref, silent: true);
      case OrderStatus.failed:
        notify(NotifKind.orderFailed, 'Livraison non aboutie',
            'Nous n\'avons pas pu vous livrer ${o.ref}. Le dispatch vous rappelle pour reprogrammer.',
            ref: o.ref);
      case OrderStatus.cancelled:
        notify(NotifKind.orderCancelled, 'Commande annulée',
            'Votre commande ${o.ref} est annulée. Aucun paiement n\'est demandé.',
            ref: o.ref, silent: true);
      case OrderStatus.received:
        break;
    }
    notifyListeners();
  }

  /// Compare la bouteille scannée par le client à celle préparée pour sa commande.
  BottleCheck checkOrderBottle(GasOrder o, String code) {
    final c = code.trim().toUpperCase();
    final f = formatFromCode(c);
    if (f == null) return BottleCheck.invalid;
    final expected = o.bottleCode?.trim().toUpperCase();
    if (expected == null || expected.isEmpty) return BottleCheck.unknown;
    return c == expected ? BottleCheck.match : BottleCheck.mismatch;
  }

  /// Le client a scanné la bonne bouteille (ou une bouteille non vérifiable) : livraison confirmée.
  /// La confirmation part au dashboard avec le numéro scanné.
  Future<void> confirmDelivery(GasOrder o, {String? scanned}) async {
    if (scanned != null) o.scannedBottle = scanned.trim().toUpperCase();
    onOrderStatus(o, OrderStatus.closed);
    await _enqueue('confirm', {'ref': o.ref, 'bottle': o.scannedBottle, 'expected': o.bottleCode},
        id: 'confirm-${o.ref}');
  }

  /// Le client a scanné une autre bouteille que celle de sa commande : signalement au dashboard.
  /// La commande reste « livrée » tant que le dispatch n'a pas tranché.
  Future<void> reportWrongBottle(GasOrder o, String scanned) async {
    o.scannedBottle = scanned.trim().toUpperCase();
    await store.writeOrders(orders);
    notify(NotifKind.info, 'Signalement envoyé',
        '${o.ref} : la bouteille scannée (${o.scannedBottle}) ne correspond pas à votre commande. Le dispatch vous rappelle.',
        ref: o.ref, silent: true);
    await _enqueue('confirm', {'ref': o.ref, 'bottle': o.scannedBottle, 'expected': o.bottleCode},
        id: 'confirm-${o.ref}-${o.scannedBottle}');
    notifyListeners();
  }

  /// Recharge l'état de mes commandes depuis le dashboard (statut, bouteille préparée, poids, livreur).
  /// Sans effet en démonstration ; les notifications, elles, viennent de [pullNotifications].
  Future<void> refreshOrders() async {
    if (session?.role != Role.client || api.isDemo || !online) return;
    try {
      final rows = await api.fetchMyOrders();
      if (rows == null) return;
      var changed = false;
      for (final r in rows) {
        final key = r['client_ref'] as String? ?? '';
        final matches = orders.where((o) => 'order-${o.ref}' == key || o.ref == r['ref']);
        if (matches.isEmpty) {
          // Recharge faite d'un autre téléphone ou par WhatsApp : elle rejoint l'historique.
          // Seules les livraisons terminées sont reprises, jamais une commande en cours.
          final done = orderStatusFromServer(r['status'] as String?);
          if (r['ref'] is String && (done == OrderStatus.delivered || done == OrderStatus.closed)) {
            orders.add(GasOrder.fromServer(r));
            orders.sort((a, b) => a.createdAt.compareTo(b.createdAt));
            changed = true;
          }
          continue;
        }
        final o = matches.first;
        final next = orderStatusFromServer(r['status'] as String?);
        final bottle = r['bottle'] as String?;
        final weight = (r['weighed_kg'] as num?)?.toDouble();
        final driver = r['driver'] as String?;
        // Une confirmation déjà faite sur le téléphone ne revient pas en arrière.
        final status = (o.status == OrderStatus.closed && next == OrderStatus.delivered) ? o.status : next;
        if (o.status != status || (bottle != null && o.bottleCode != bottle) ||
            (weight != null && o.weighed != weight) || (driver != null && o.driverName != driver)) {
          o.status = status;
          if (bottle != null) o.bottleCode = bottle;
          if (weight != null) o.weighed = weight;
          if (driver != null) o.driverName = driver;
          changed = true;
        }
        if (o.sync == SyncStatus.pending) {
          o.sync = SyncStatus.synced;
          changed = true;
        }
      }
      if (changed) {
        await store.writeOrders(orders);
        notifyListeners();
      }
    } catch (_) {
      // réseau instable : nouvel essai au prochain passage
    }
  }

  /// Le client annule tant que la bouteille n'est pas préparée.
  Future<void> cancelOrder(GasOrder o) async {
    if (!o.status.cancellable) return;
    final previous = o.status;
    // Commande pas encore partie au serveur (hors ligne) : on la retire simplement de la file.
    final waiting = queue.indexWhere((a) => a.type == 'order' && a.payload['ref'] == o.ref);
    onOrderStatus(o, OrderStatus.cancelled);
    if (waiting >= 0) {
      queue.removeAt(waiting);
      await store.writeQueue(queue);
      notifyListeners();
      return;
    }
    await _enqueue('cancel', {'ref': o.ref, 'previous': previous.name}, id: 'cancel-${o.ref}');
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
    c.closedAt = DateTime.now();
    notify(NotifKind.courseDone, 'Course clôturée',
        '${c.ref} · ${c.clientName}${c.weight == null ? '' : ' · ${kg(c.weight!)}'}. Reçu envoyé par WhatsApp.',
        ref: c.ref, silent: true);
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

  /// Livraison de matériel à remplacer : pas de bouteille ni de pesée, le livreur remet la pièce.
  Future<void> deliverEquipment(Course c) async {
    c.receiptSent = true;
    c.status = 'done';
    c.closedAt = DateTime.now();
    notify(NotifKind.courseDone, 'Livraison de matériel faite',
        '${c.ref} · ${c.clientName} : ${c.type.what(c.format)} remis. Reçu envoyé par WhatsApp.',
        ref: c.ref, silent: true);
    notifyListeners();
    await _enqueue('delivery', {
      'ref': c.ref,
      'kind': 'materiel',
      'payment': c.payment.name,
      'at': DateTime.now().toIso8601String(),
    }, id: 'delivery-${c.ref}');
  }

  void failCourse(Course c, String reason) {
    c.status = 'failed';
    c.closedAt = DateTime.now();
    notify(NotifKind.courseFailed, 'Course renvoyée au dispatch',
        '${c.ref} · ${c.clientName} : $reason', ref: c.ref, silent: true);
    notifyListeners();
    _enqueue('delivery', {'ref': c.ref, 'failed': reason}, id: 'fail-${c.ref}');
  }

  Course? nextCourse(Course current) {
    for (final c in courses) {
      if (c != current && c.status != 'done' && c.status != 'failed') return c;
    }
    return null;
  }


  // ================= HORAIRES D'OUVERTURE ============================
  String _openSig = '';

  String _openSignature() => depots.map((d) => '${d.id}:${d.open ? 1 : 0}').join(',');

  /// Appelé chaque minute : l'ouverture ou la fermeture arrive d'elle-même, à l'heure réglée.
  void _refreshOpenStatus() {
    final sig = _openSignature();
    if (sig != _openSig) {
      _openSig = sig;
      notifyListeners();
    }
  }

  /// Remet les horaires réglés par les vendeurs sur les dépôts (démonstration, ou avant la réponse du serveur).
  void applyStoredHours() {
    final saved = store.readSiteHours();
    depots = [
      for (final d in depots)
        saved[d.id] == null ? d : d.copyWith(opensMin: saved[d.id]![0], closesMin: saved[d.id]![1]),
    ];
    _openSig = _openSignature();
  }

  /// Le vendeur règle ses heures d'ouverture et de fermeture : le statut Ouvert / Fermé de son
  /// point de vente suit ces heures, pour lui comme pour les clients. Retourne false si les heures
  /// sont identiques.
  Future<bool> setSiteHours(int opensMin, int closesMin) async {
    if (opensMin == closesMin) return false;
    depots = [
      for (final d in depots)
        d.id == siteId ? d.copyWith(opensMin: opensMin, closesMin: closesMin) : d,
    ];
    final saved = store.readSiteHours()..[siteId] = [opensMin, closesMin];
    await store.writeSiteHours(saved);
    _openSig = _openSignature();
    notifyListeners();
    await _enqueue('hours', {'site': siteId, 'open': Depot.clock(opensMin), 'close': Depot.clock(closesMin)},
        id: newId('hours'));
    return true;
  }

  /// Horaires et statut des points de vente tels que le serveur les connaît (changés par un vendeur
  /// ou le dashboard). Un réglage en attente d'envoi sur ce téléphone reste prioritaire.
  Future<void> refreshSites() async {
    if (api.isDemo || !online) return;
    try {
      final list = await api.fetchSites();
      if (list == null) return;
      final pendingMine = queue.any((a) => a.type == 'hours');
      depots = [
        for (final d in depots)
          () {
            final j = list.where((x) => x['code'] == d.id).firstOrNull;
            if (j == null) return d;
            final o = Depot.parseClock(j['opens']), c = Depot.parseClock(j['closes']);
            final keepHours = pendingMine && d.id == siteId;
            return d.copyWith(
              opensMin: keepHours ? null : o,
              closesMin: keepHours ? null : c,
              forceClosed: j['is_open'] is bool ? !(j['is_open'] as bool) : null,
              stock6: (j['full_6'] as num?)?.toInt(),
              stock12: (j['full_12'] as num?)?.toInt(),
            );
          }(),
      ];
      _openSig = _openSignature();
      notifyListeners();
    } catch (_) {
      // réseau instable : on réessaiera
    }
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
    String? customerName,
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
      customerName: (customerName == null || customerName.trim().isEmpty) ? null : customerName.trim(),
      siteId: siteId,
      vendorPhone: session?.phone ?? '',
      scannedAt: DateTime.now(),
    );
    sales.add(sale);
    // Stock local mis à jour tout de suite, même hors ligne.
    final wasLow = stock.low(f);
    stock.addFull(f, -1);
    stock.fullSerials.remove(code);
    if (type == SaleType.exchange) stock.addEmpty(f, 1);
    await store.writeSales(sales);
    await store.writeStock(stock);
    if (!wasLow && stock.low(f)) {
      notify(NotifKind.lowStock, 'Stock bas · ${f.label}',
          '${stock.full(f)} pleine(s) restante(s), seuil ${stock.threshold(f)}. Demandez un réassort.');
    }
    await _enqueue('sale', sale.toJson(), id: sale.id);
    return sale;
  }

  // Commandes du site et clients ----------------------------------------
  /// Recharge les commandes du site depuis le dashboard (vendeur connecté, réseau disponible).
  /// Garde la liste locale si le serveur ne répond pas. Sans effet en démonstration.
  Future<void> refreshSiteOrders() async {
    if (session?.role != Role.vendor || api.isDemo || !online) return;
    try {
      final fresh = await api.fetchSiteOrders();
      if (fresh == null) return;
      siteOrders = fresh;
      await store.writeSiteOrders(siteOrders);
      notifyListeners();
    } catch (_) {
      // réseau instable : nouvel essai au prochain passage
    }
  }

  /// Commandes à suivre en premier (les plus récentes d'abord).
  List<SiteOrder> get siteOrdersOpen =>
      siteOrders.where((o) => o.open).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// Clients du site : commandes + achats au comptoir regroupés par numéro.
  /// Une vente sans numéro de client ne crée pas de fiche.
  List<SiteClient> get siteClients {
    final byPhone = <String, SiteClient>{};
    String key(String p) => p.replaceAll(RegExp(r'[^0-9]'), '').replaceFirst(RegExp(r'^224(?=\d{9}$)'), '');
    SiteClient entry(String phone, String? name) {
      final k = key(phone);
      final c = byPhone.putIfAbsent(k, () => SiteClient(phone: k, name: ''));
      if (name != null && name.trim().isNotEmpty && c.name.isEmpty) c.name = name.trim();
      return c;
    }

    for (final o in siteOrders) {
      if (key(o.clientPhone).isEmpty) continue;
      entry(o.clientPhone, o.clientName).orders.add(o);
    }
    for (final s in sales) {
      final p = s.customerPhone;
      if (p == null || key(p).isEmpty) continue;
      entry(p, s.customerName).sales.add(s);
    }
    for (final c in byPhone.values) {
      if (c.name.isEmpty) c.name = 'Client +224 ${c.phone}';
      c.orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      c.sales.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    }
    return byPhone.values.toList()
      ..sort((a, b) => (b.lastActivity ?? DateTime(2000)).compareTo(a.lastActivity ?? DateTime(2000)));
  }

  /// Applique un nouveau statut reçu du dashboard et prévient le vendeur.
  /// [force] : annonce aussi un statut déjà en place (nouvelle commande « reçue »).
  void onSiteOrderStatus(SiteOrder o, OrderStatus next, {bool force = false}) {
    if (o.status == next && !force) return;
    o.status = next;
    if (next == OrderStatus.assigned) o.driverName ??= 'Mamadou Diallo';
    if (next == OrderStatus.delivered || next == OrderStatus.closed) o.deliveredAt ??= DateTime.now();
    final (title, body) = switch (next) {
      OrderStatus.assigned => ('Livreur affecté', '${o.ref} : ${o.driverName ?? 'un livreur'} prend la commande de ${o.clientName}.'),
      OrderStatus.prepared => o.type.isPurchase
          ? ('Commande à remettre', '${o.ref} : ${o.type.what(o.format)} est prêt pour ${o.clientName}, qui vient le retirer.')
          : ('Commande préparée', '${o.ref} : ${o.type.isGas ? 'la bouteille ${o.format.label}' : o.type.what(o.format)} de ${o.clientName} est prête.'),
      OrderStatus.onTheWay => ('Commande en route', '${o.ref} : ${o.driverName ?? 'le livreur'} est parti chez ${o.clientName}.'),
      OrderStatus.delivered || OrderStatus.closed => o.type.isPurchase
          ? ('Commande remise', '${o.ref} : ${o.clientName} a retiré ${o.type.what(o.format)}.')
          : ('Commande livrée', '${o.ref} : ${o.clientName} est livré(e).'),
      OrderStatus.cancelled => ('Commande annulée', '${o.ref} : ${o.clientName} a annulé sa commande.'),
      OrderStatus.failed => ('Livraison non aboutie', '${o.ref} : la livraison chez ${o.clientName} n\'a pas abouti.'),
      OrderStatus.received => ('Commande reçue', '${o.ref} · ${o.type.label} : ${o.clientName}, ${o.type.what(o.format)}.'),
    };
    notify(NotifKind.siteOrder, title, body, ref: o.ref);
    unawaited(store.writeSiteOrders(siteOrders));
    notifyListeners();
  }

  /// Achat au point de vente : le client est venu, le vendeur lui remet sa commande.
  /// Le matériel remis sort du stock du point de vente.
  Future<void> handOverSiteOrder(SiteOrder o) async {
    if (!o.type.isPurchase || !o.open) return;
    onSiteOrderStatus(o, OrderStatus.closed);
    if (o.type.isEquipment) {
      for (final e in equipment) {
        if (e.id == o.type.itemCode) e.quantity = (e.quantity - o.type.qty).clamp(0, 1 << 30);
      }
      await store.writeEquipment(equipment);
    }
    await _enqueue('handover', {'ref': o.ref, 'kind': o.type.serverJson()['kind'], 'item': o.type.itemCode, 'qty': o.type.qty},
        id: 'handover-${o.ref}');
  }

  /// Démonstration : fait avancer une commande du site d'une étape, ou en reçoit une nouvelle.
  void simulateSiteOrder() {
    const path = [OrderStatus.received, OrderStatus.assigned, OrderStatus.prepared, OrderStatus.onTheWay, OrderStatus.delivered];
    final open = siteOrdersOpen.where((o) => o.type.isDelivery && o.step >= 0 && o.step < 4).toList();
    final turn = _siteDemo++;
    if (open.isNotEmpty && turn.isOdd) {
      final o = open.last;
      onSiteOrderStatus(o, path[o.step + 1]);
      return;
    }
    final o = SiteOrder(
      ref: 'BLU-0${430 + _rnd.nextInt(60)}',
      clientName: 'Mariama Camara',
      clientPhone: '660998877',
      format: BottleFormat.kg12,
      area: 'Matoto',
      landmark: 'Face à l\'école, portail bleu',
      slot: '16h – 18h',
      payment: PaymentMethod.cash,
      createdAt: DateTime.now(),
    );
    siteOrders.insert(0, o);
    onSiteOrderStatus(o, OrderStatus.received, force: true);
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
    final missing = r.expected.where((e) => !r.scanned.contains(e)).length;
    notify(
        NotifKind.restockReceived,
        missing == 0 ? 'Réassort réceptionné' : 'Réassort incomplet',
        missing == 0
            ? '${r.ref} · ${r.scanned.length} bouteilles ${r.format.label} ajoutées au stock.'
            : '${r.ref} · ${r.scanned.length} reçues, $missing manquante(s) signalée(s) au dépôt.',
        ref: r.ref,
        silent: true);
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

  Future<void> requestRestock(BottleFormat f, int qty) {
    notify(NotifKind.restockRequested, 'Demande de réassort envoyée',
        '$qty bouteilles ${f.label} demandées au dépôt. Vous serez prévenu quand le réassort part.',
        silent: true);
    return _enqueue('restock', {'request': true, 'site': siteId, 'format': f.name, 'qty': qty});
  }

  Future<void> reportEquipment(Equipment e, String note) async {
    e.ok = false;
    await store.writeEquipment(equipment);
    notify(NotifKind.equipmentReported, 'Signalement transmis',
        '${e.name}${note.isEmpty ? '' : ' : $note'}. Le dashboard est prévenu.',
        silent: true);
    await _enqueue('restock', {'equipment': e.id, 'site': siteId, 'note': note});
  }

  Future<void> sellAccessory(Equipment e) async {
    if (e.quantity <= 0) return;
    final wasLow = e.low;
    e.quantity--;
    await store.writeEquipment(equipment);
    if (!wasLow && e.low) {
      notify(NotifKind.lowStock, 'Stock bas · ${e.name}',
          '${e.quantity} en stock, seuil ${e.threshold}. Pensez à le demander au prochain réassort.');
    }
    await _enqueue('sale', {'accessory': e.id, 'site': siteId, 'at': DateTime.now().toIso8601String()});
  }

  Future<void> closeDay() {
    notify(NotifKind.dayClosed, 'Journée clôturée',
        '${salesToday.length} vente(s) · ${gnf(revenueToday, withUnit: true)}. Le bilan est envoyé au dashboard.',
        silent: true);
    return _enqueue('sale', {
      'closeDay': true,
      'site': siteId,
      'sales': salesToday.length,
      'total': revenueToday,
      'cash': revenueBy((p) => p == PaymentMethod.cash),
      'stock': stock.toJson(),
      'at': DateTime.now().toIso8601String(),
    });
  }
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
