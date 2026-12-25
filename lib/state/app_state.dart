import '../core/i18n.dart';
import 'dart:async';
import 'dart:math';

import 'package:geolocator/geolocator.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import '../core/format.dart';
import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/mock_data.dart';
import '../data/models.dart';
import '../data/push_service.dart';
import '../data/workspace.dart';

/// État global de l'application : session, données des trois espaces,
/// file d'envoi hors ligne et synchronisation automatique.
class AppState extends ChangeNotifier {
  AppState(this.store, this.api, {PushService? push})
      : push = push ?? PushService() {
    this.push.onMessage = _receivePushNotification;
    this.push.onRegistered = _registerPushDevice;
  }

  final LocalStore store;
  final ApiClient api;
  final PushService push;

  UserSession? session;
  bool _clientProfileNamePromptPending = false;

  // Notifications -------------------------------------------------------
  List<AppNotification> notifications = [];
  final _notifController = StreamController<AppNotification>.broadcast();
  final List<AppNotification> _pendingPushNotifications = [];
  bool _pushStateReady = false;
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
  // Avec le vrai serveur, la liste vient de lui (copie gardée pour le hors ligne).
  late List<Depot> depots = _initialDepots();
  Position? _position;
  List<GasOrder> orders = [];

  /// Bouteille suivie du client ; null tant qu'aucune ne lui est rattachée.
  late Bottle? myBottle = api.isDemo ? MockData.myBottle : null;

  /// Adresses de livraison du client, gardées sur le téléphone.
  List<SavedAddress> get addresses {
    final owner = _owner;
    if (owner == null) return const [];
    final saved = store.readAddresses(owner);
    return saved.isEmpty && api.isDemo ? MockData.addresses : saved;
  }

  Future<void> addAddress(SavedAddress a) async {
    final owner = _owner;
    if (owner == null) return;
    await store.writeAddresses(owner, [...addresses, a]);
    _applyDistances();
    notifyListeners();
  }

  Future<void> removeAddress(int index) async {
    final owner = _owner;
    if (owner == null) return;
    await store.writeAddresses(owner, [...addresses]..removeAt(index));
    _applyDistances();
    notifyListeners();
  }

  // Données livreur ---------------------------------------------------
  // Avec le vrai serveur, rien ne part des données de démonstration.
  late List<Course> courses = _initialCourses();

  // Données vendeur ---------------------------------------------------
  late SiteStock stock = _initialStock();
  late List<Equipment> equipment = _initialEquipment();
  List<Sale> sales = [];
  late Restock? restock = api.isDemo ? MockData.vendorRestock() : null;

  List<Depot> _initialDepots() =>
      api.isDemo ? List.of(MockData.depots) : store.readSites();

  /// Position du téléphone, seulement si le client l'a déjà autorisée : rien n'est demandé ici.
  Future<void> _readPosition() async {
    try {
      final p = await Geolocator.checkPermission();
      if (p == LocationPermission.whileInUse || p == LocationPermission.always) {
        _position = await Geolocator.getLastKnownPosition() ?? _position;
      }
    } catch (_) {
      // pas de service de localisation : on se contente des adresses
    }
  }

  /// Distances réelles : depuis le téléphone, sinon depuis la première adresse avec un point GPS.
  void _applyDistances() {
    if (api.isDemo) return;
    final a = addresses.where((x) => x.hasPoint).firstOrNull;
    final lat = _position?.latitude ?? a?.lat, lng = _position?.longitude ?? a?.lng;
    depots = [
      for (final d in depots)
        d.withDistance(
            lat == null || lng == null || d.latitude == null || d.longitude == null
                ? null
                : Geolocator.distanceBetween(lat, lng, d.latitude!, d.longitude!) / 1000),
    ];
  }

  List<Course> _initialCourses() =>
      api.isDemo ? MockData.courses() : <Course>[];
  List<Equipment> _initialEquipment() =>
      api.isDemo ? MockData.vendorEquipment() : <Equipment>[];
  SiteStock _initialStock() =>
      api.isDemo ? MockData.vendorStock() : stockFromWorkspace(const {});

  /// File d'envoi propre au compte connecté (une seule en démonstration).
  String? get _queueOwner => api.isDemo ? null : session?.phone;
  Future<void> _saveQueue() => store.writeQueue(queue, _queueOwner);

  /// Commandes de clients rattachées au site du vendeur.
  List<SiteOrder> siteOrders = [];

  final _rnd = Random();

  // ------------------------------------------------------------------
  Future<void> init() async {
    session = store.readSession();
    // Compte examinateur resté ouvert : la démonstration reprend (à faire avant toute donnée).
    if (session?.token == 'review' && api.backend != null) api.reviewing = true;
    if (!api.isDemo && session != null) {
      if (session!.token == 'demo') {
        // Passage de la démonstration au vrai serveur : les données d'essai sont effacées.
        await store.clearAccountData();
        session = null;
      } else if (!api.signedIn) {
        session = null; // connexion expirée : on redemande le code
      }
      if (session == null) await store.writeSession(null);
    }
    // Un compte déjà connecté a forcément passé la présentation.
    onboardingDone = store.onboardingDone || session != null;
    queue = api.isDemo || session != null ? store.readQueue(_queueOwner) : [];
    orders = store.readOrders();
    sales = store.readSales();
    stock = store.readStock() ?? _initialStock();
    final eq = store.readEquipment();
    if (eq.isNotEmpty) equipment = eq;
    if (session?.role == Role.vendor && sales.isEmpty && api.isDemo) {
      sales = MockData.vendorSalesSeed(
          session!.siteId ?? 'taouyah', session!.phone);
    }
    siteOrders = store.readSiteOrders();
    if (session?.role == Role.vendor && siteOrders.isEmpty && api.isDemo) {
      siteOrders = [...MockData.typedSiteOrders(), ...MockData.siteOrders()];
    }
    if (session?.role == Role.client && orders.isEmpty && api.isDemo) {
      orders = MockData.pastRefills();
    }
    applyStoredHours();
    _applyDistances();
    applyEquipmentPrices(store.readEquipmentPrices());
    final cached = store.readWorkspace();
    if (!api.isDemo && session != null && cached != null)
      _applyWorkspace(cached, fromCache: true);

    if (session != null) {
      notifications = store.readNotifications(session!.phone);
      await _seedWelcome();
      if (!api.isDemo) unawaited(_startPushRegistration());
    }
    _pushStateReady = true;
    if (session == null) {
      _pendingPushNotifications.clear();
    } else {
      for (final notification in _pendingPushNotifications) {
        _addNotification(notification);
      }
      _pendingPushNotifications.clear();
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
        refreshWorkspace();
        sendHeartbeat();
      }
    });
    // Nouvel essai régulier : le réseau peut revenir sans changer d'interface.
    _retryTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      flush();
      pullNotifications();
      refreshSiteOrders();
      refreshOrders();
      refreshSites();
      refreshWorkspace();
      sendHeartbeat();
      _refreshOpenStatus();
    });
    notifyListeners();
    unawaited(refreshSites());
    unawaited(flush());
    unawaited(pullNotifications());
    unawaited(refreshSiteOrders());
    unawaited(refreshOrders());
    unawaited(refreshWorkspace());
    unawaited(refreshEquipmentPrices());
    unawaited(sendHeartbeat());
  }

  /// Signale au dashboard que ce téléphone est en ligne, avec ses envois en attente.
  Future<void> sendHeartbeat() async {
    if (api.isDemo || session == null || !online) return;
    try {
      await api.heartbeat(pending: pendingCount);
    } catch (_) {
      // sans importance : nouvel essai au prochain passage
    }
  }

  Future<void> refreshEquipmentPrices() async {
    if (api.isDemo || session?.role != Role.client || !online) return;
    final rows = await api.fetchEquipmentPrices();
    if (rows == null) return;
    applyEquipmentPrices(rows);
    await store.writeEquipmentPrices(rows);
    notifyListeners();
  }

  // Données de travail du serveur ----------------------------------------
  /// Courses du livreur ; stock, matériel et réassort du vendeur. Sans effet en démonstration.
  Future<void> refreshWorkspace() async {
    final role = session?.role;
    if (api.isDemo || !online || role == null) return;
    final owner = _owner;
    try {
      final ws = await api.fetchWorkspace();
      // Déconnexion ou autre compte pendant l'appel : la réponse n'est plus la bonne.
      if (ws == null || owner != _owner) return;
      if (role == Role.driver) {
        final points = await api.fetchOrderLocations();
        if (owner != _owner) return;
        if (points != null) ws['locations'] = points;
      }
      _applyWorkspace(ws);
      await store.writeWorkspace(ws);
      if (role == Role.vendor) {
        await store.writeStock(stock);
        await store.writeEquipment(equipment);
      }
      notifyListeners();
    } catch (_) {
      // réseau instable : nouvel essai au prochain passage
    }
  }

  void _applyWorkspace(Map<String, dynamic> ws, {bool fromCache = false}) {
    applyServerPrices(ws['prices']);
    if (session?.role == Role.client) {
      myBottle = Bottle.fromServer(ws['bottle']);
    } else if (session?.role == Role.driver) {
      final previous = {for (final c in courses) c.ref: c};
      final fresh = coursesFromWorkspace(ws);
      // L'objet déjà affiché est gardé : ce que le livreur a commencé ou terminé sur ce
      // téléphone reste, et il n'est remplacé que si le dashboard a changé la course.
      Course keep(Course next) {
        final old = previous[next.ref];
        if (old == null) return next;
        final started = old.weight != null ||
            old.closedAt != null ||
            (old.status == 'inProgress' && old.bottleCode != null);
        if (!started && old.status != next.status) return next;
        old.lat = next.lat ?? old.lat;
        old.lng = next.lng ?? old.lng;
        return old;
      }

      final merged = [
        for (final c in fresh) keep(c),
        for (final c in courses)
          if (c.closedAt != null && !fresh.any((f) => f.ref == c.ref)) c,
      ];
      for (final c in merged) {
        // Livraison encore en attente d'envoi : la course n'est plus à faire.
        final waiting = queue
            .where((a) => a.type == 'delivery' && a.payload['ref'] == c.ref)
            .firstOrNull;
        if (waiting != null)
          c.status = waiting.payload.containsKey('failed') ? 'failed' : 'done';
      }
      courses = merged;
    } else if (session?.role == Role.vendor) {
      // Tant que des ventes attendent d'être envoyées, le stock du téléphone est le plus à jour.
      // Le cache est plus ancien que le stock enregistré : seul le réassort en est repris.
      if (!fromCache &&
          !queue.any(
              (a) => const {'sale', 'restock', 'handover'}.contains(a.type))) {
        stock = stockFromWorkspace(ws);
        equipment = equipmentFromWorkspace(ws);
      }
      final next = restockFromWorkspace(ws);
      if (next != null &&
          queue.any(
              (a) => a.type == 'restock' && a.payload['ref'] == next.ref)) {
        restock = null; // réception déjà faite, en attente d'envoi
      } else if (next?.ref != restock?.ref) {
        restock = next; // un réassort en cours de scan est conservé
      }
    }
  }

  void _onWentOffline() {
    if (session == null) return;
    notify(
        NotifKind.offline,
        tr('Vous êtes hors ligne', 'You are offline'),
        tr('Vous pouvez continuer à travailler : tout est gardé sur le téléphone et envoyé au retour du réseau.',
            'You can keep working: everything is saved on the phone and sent when the network returns.'),
        silent: true);
  }

  bool _hasNetwork(List<ConnectivityResult> r) =>
      r.any((c) => c != ConnectivityResult.none);

  @override
  void dispose() {
    _connSub?.cancel();
    _retryTimer?.cancel();
    _notifController.close();
    unawaited(push.dispose());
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
          id: newId('n'),
          kind: kind,
          title: title,
          body: body,
          at: DateTime.now(),
          ref: ref,
          read: silent),
      banner: banner && !silent,
    );
  }

  void _addNotification(AppNotification n, {bool banner = true}) {
    if (notifications.any((existing) => existing.id == n.id)) return;
    notifications.insert(0, n);
    if (notifications.length > 100)
      notifications.removeRange(100, notifications.length);
    final owner = _owner;
    if (owner != null)
      unawaited(store.writeNotifications(owner, notifications));
    if (banner && !n.read && !_notifController.isClosed)
      _notifController.add(n);
    notifyListeners();
  }

  void _receivePushNotification(AppNotification notification) {
    if (!_pushStateReady) {
      _pendingPushNotifications.add(notification);
      return;
    }
    if (_owner == null) return;
    _addNotification(notification);
    unawaited(pullNotifications());
  }

  Future<void> _startPushRegistration() async {
    if (api.isDemo || session == null) return;
    try {
      await push.register();
    } catch (e) {
      debugPrint('Enregistrement FCM indisponible : $e');
    }
  }

  Future<void> _registerPushDevice(String installationId) async {
    if (api.isDemo || session == null) return;
    try {
      await api.registerPushDevice(installationId, push.platform);
    } catch (e) {
      // Le RPC est déployé par le dashboard; l'échec ne bloque jamais la connexion.
      debugPrint('Installation Firebase non enregistrée : $e');
    }
  }

  Future<void> _requestPushPermissionAndRegister() async {
    await push.requestPermission();
    await _startPushRegistration();
  }

  Future<void> _unregisterPushToken() async {
    if (api.isDemo || session == null) return;
    final installationId = push.installationId;
    if (installationId == null || installationId.isEmpty) return;
    try {
      await api
          .unregisterPushDevice(installationId)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // La déconnexion locale reste prioritaire si le serveur est hors ligne.
    } finally {
      try {
        await push.unregister();
      } catch (_) {}
    }
  }

  void _persistNotifications() {
    final owner = _owner;
    if (owner != null)
      unawaited(store.writeNotifications(owner, notifications));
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
    unawaited(_tell(
        () => api.markNotificationsRead(unread.map((n) => n.id).toList())));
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
      final fresh =
          await api.fetchNotifications(since: store.readNotifCursor(owner));
      if (fresh.isEmpty) return;
      fresh.sort((a, b) => a.at.compareTo(b.at));
      for (final n in fresh) {
        if (notifications.any((x) => x.id == n.id)) continue;
        _addNotification(n, banner: !n.read);
      }
      await store.writeNotifCursor(
          owner, fresh.last.at.toUtc().toIso8601String());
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
        notify(
            NotifKind.info,
            tr('Bienvenue sur blue energy', 'Welcome to blue energy'),
            tr('Vous serez prévenu ici à chaque étape : commande confirmée, livreur affecté, bouteille préparée, livraison.',
                'You will be notified here at every step: order confirmed, driver assigned, bottle prepared, delivery.'),
            banner: false);
      case Role.driver:
        if (!api.isDemo) break;
        final todo = coursesTodo;
        if (todo > 0) {
          final first = courses
              .firstWhere((c) => c.status != 'done' && c.status != 'failed');
          notify(
              NotifKind.courseAssigned,
              tr('$todo course${todo > 1 ? 's' : ''} vous attendent',
                  '$todo run${todo > 1 ? 's are' : ' is'} waiting for you'),
              tr('Première course : ${first.ref} · ${first.clientName} (${first.area}), créneau ${first.slot}.',
                  'First run: ${first.ref} · ${first.clientName} (${first.area}), time slot ${trv(first.slot)}.'),
              ref: first.ref,
              banner: false);
        }
      case Role.vendor:
        if (!api.isDemo) break;
        final r = restock;
        if (r != null) {
          notify(
              NotifKind.restockOnTheWay,
              tr('Réassort en route', 'Restock on the way'),
              tr('${r.ref} · ${r.expected.length} bouteilles ${r.format.label} depuis ${r.from}.',
                  '${r.ref} · ${r.expected.length} × ${r.format.label} bottles from ${r.from}.'),
              ref: r.ref,
              banner: false);
        }
        for (final f in BottleFormat.values.where(stock.low)) {
          notify(
              NotifKind.lowStock,
              tr('Stock bas · ${f.label}', 'Low stock · ${f.label}'),
              tr('${stock.full(f)} pleine(s) en stock, seuil ${stock.threshold(f)}. Demandez un réassort.',
                  '${stock.full(f)} full in stock, threshold ${stock.threshold(f)}. Request a restock.'),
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
        if (o != null &&
            o.sync != SyncStatus.pending &&
            o.status != OrderStatus.delivered) {
          advanceOrderDemo(o);
        } else {
          notify(
              NotifKind.info,
              tr('Pensez à votre prochaine bouteille',
                  'Think about your next bottle'),
              tr('D\'après vos habitudes, votre bouteille sera bientôt vide. Commandez en deux gestes.',
                  'Based on your habits, your bottle will soon be empty. Order in two taps.'));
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
          notify(
              NotifKind.courseAssigned,
              tr('Nouvelle course', 'New run'),
              tr('${c.ref} · ${c.clientName} (${c.area}), créneau ${c.slot}.',
                  '${c.ref} · ${c.clientName} (${c.area}), time slot ${trv(c.slot)}.'),
              ref: c.ref);
        } else if (step == 1) {
          final open = courses
              .where((c) => c.status == 'toPrepare' || c.status == 'ready');
          if (open.isEmpty) {
            notify(
                NotifKind.message,
                tr('Message du dispatch', 'Message from dispatch'),
                tr('Bonne tournée ! Appelez-nous en cas de blocage.',
                    'Have a good round! Call us if you get stuck.'));
          } else {
            final c = open.last;
            c.status = 'failed';
            notify(
                NotifKind.courseCancelled,
                tr('Course annulée', 'Run cancelled'),
                tr('${c.ref} · ${c.clientName} a annulé sa commande. Elle est retirée de votre liste.',
                    '${c.ref} · ${c.clientName} cancelled the order. It has been removed from your list.'),
                ref: c.ref);
          }
        } else {
          notify(
              NotifKind.message,
              tr('Message du dispatch', 'Message from dispatch'),
              tr('Pensez à scanner la bouteille vide reprise chez le client.',
                  'Remember to scan the empty bottle collected from the customer.'));
        }
      case Role.vendor:
        if (step == 3) {
          simulateSiteOrder();
        } else if (step == 0) {
          restock ??= MockData.vendorRestock();
          final r = restock!;
          notify(
              NotifKind.restockOnTheWay,
              tr('Réassort en route', 'Restock on the way'),
              tr('${r.ref} · ${r.expected.length} bouteilles ${r.format.label} depuis ${r.from}. Scannez-les à l\'arrivée.',
                  '${r.ref} · ${r.expected.length} × ${r.format.label} bottles from ${r.from}. Scan them on arrival.'),
              ref: r.ref);
        } else if (step == 1) {
          notify(
              NotifKind.saleRejected,
              tr('Vente refusée par le dashboard',
                  'Sale rejected by the dashboard'),
              tr('BLU-12K-003902 : bouteille bloquée (en attente de requalification). Reprenez-la au client.',
                  'BLU-12K-003902: bottle blocked (awaiting requalification). Take it back from the customer.'));
        } else {
          notify(
              NotifKind.stockGap,
              tr('Écart de stock constaté', 'Stock gap detected'),
              tr('La clôture d\'hier montre 2 bouteilles de différence avec le dépôt. Recomptez avant la clôture du jour.',
                  'Yesterday’s closing shows a 2-bottle difference with the depot. Recount before today’s closing.'));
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

  Future<void> requestOtp(String email) => api.requestOtp(email);

  /// [chooseRole] est appelé pour un livreur ou vendeur confirmé ; `null` en retour
  /// annule la connexion. S'il reste des actions à envoyer, l'espace ne change pas :
  /// le serveur les refuserait sous un autre rôle. Un livreur qui a des livraisons en
  /// cours doit confirmer ([confirmLeaveDeliveries]) avant de passer en client.
  Future<void> verifyOtp(String email, String code,
      {Future<Role?> Function(List<Role> choices)? chooseRole,
      Future<bool> Function(int count)? confirmLeaveDeliveries}) async {
    var s = await api.verifyOtp(email, code);
    if (chooseRole != null &&
        api.roleChoices.length > 1 &&
        store.readQueue(s.phone).isEmpty) {
      var picked = await chooseRole(api.roleChoices);
      if (picked == null) {
        await api.signOut();
        return;
      }
      if (s.role == Role.driver &&
          picked == Role.client &&
          api.openDeliveries > 0 &&
          confirmLeaveDeliveries != null &&
          !await confirmLeaveDeliveries(api.openDeliveries)) {
        picked = Role.driver;
      }
      if (picked != s.role) {
        try {
          s = await api.chooseRole(picked);
        } catch (_) {
          await api.signOut();
          rethrow;
        }
      }
    }
    await _openSession(s);
  }

  /// Demande de rôle livreur / vendeur, à confirmer par l'administrateur.
  Future<void> requestStaffRole(String fullName, String phone, Role role) =>
      api.requestStaffRole(fullName, phone, role);

  /// Nouveau client : crée son profil puis ouvre son espace.
  Future<void> completeSignUp(String fullName, String phone) async =>
      _openSession(await api.createClientProfile(fullName, phone));

  /// Inscription abandonnée : la connexion ouverte par le code est fermée.
  Future<void> abandonSignUp() => api.signOut();

  Future<void> _openSession(UserSession s) async {
    if (api.reviewing) {
      // Les données d'essai remplacent tout ce qui venait du serveur.
      await store.clearAccountData();
      _resetData();
    } else if (!api.isDemo && store.dataOwner != s.phone) {
      // Un autre compte sur ce téléphone : rien de l'ancien ne doit apparaître.
      await store.clearAccountData();
      _resetData();
      await store.writeDataOwner(s.phone);
    }
    session = s;
    _clientProfileNamePromptPending = s.role == Role.client &&
        (s.name.trim().isEmpty ||
            const {'client', 'customer'}.contains(s.name.trim().toLowerCase()));
    await store.writeSession(s);
    if (!api.isDemo) queue = store.readQueue(s.phone);
    if (s.role == Role.vendor && sales.isEmpty && api.isDemo) {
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
    unawaited(_requestPushPermissionAndRegister());
    unawaited(pullNotifications());
    unawaited(refreshSiteOrders());
    unawaited(refreshOrders());
    unawaited(refreshWorkspace());
    unawaited(flush());
    unawaited(sendHeartbeat());
  }

  bool takeClientProfileNamePrompt() {
    final pending = _clientProfileNamePromptPending;
    _clientProfileNamePromptPending = false;
    return pending;
  }

  Future<void> updateClientProfileName(String fullName) async {
    final current = session;
    final normalized = fullName.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (current == null || current.role != Role.client) {
      throw ApiException(
          tr('Profil client indisponible', 'Customer profile unavailable'));
    }
    if (normalized.length < 2 || normalized.length > 80) {
      throw ApiException(tr('Le nom doit contenir entre 2 et 80 caractères',
          'Name must be 2 to 80 characters'));
    }
    if (!api.isDemo && !online) {
      throw ApiException(tr('Connectez-vous à Internet pour modifier votre nom',
          'Connect to the internet to update your name'));
    }
    await api.updateClientProfileName(normalized);
    final updated = current.copyWith(name: normalized);
    session = updated;
    await store.writeSession(updated);
    notifyListeners();
  }

  /// Demande de suppression du compte client, envoyée au service client par la
  /// discussion `support` : l'équipe supprime le compte et ses données.
  Future<void> requestAccountDeletion() async {
    final current = session;
    if (current == null || current.role != Role.client) {
      throw ApiException(
          tr('Profil client indisponible', 'Customer profile unavailable'));
    }
    if (!api.isDemo && !online) {
      throw ApiException(tr('Connectez-vous à Internet pour envoyer la demande',
          'Connect to the internet to send the request'));
    }
    await api.sendChat(
        'support',
        'SUPPRESSION DE COMPTE : je demande la suppression de mon compte et de mes données. '
            '(${current.name}, +224 ${current.phone})',
        newId('delete-account'));
  }

  Future<void> logout() async {
    if (session == null) return;
    // Capture the active account before clearing session state. Push cleanup is
    // best-effort and must not hold the visible logout transition.
    final pushCleanup = _unregisterPushToken();
    // Envoyé tant que la connexion est ouverte : le dashboard voit le téléphone hors ligne.
    final offline = _sendOffline();
    notifications = [];
    session = null;
    if (!api.isDemo) queue = []; // elle reste enregistrée au nom du compte
    await store.writeSession(null);
    if (api.reviewing) await _endReview();
    notifyListeners();
    await offline;
    await api.signOut();
    await pushCleanup;
  }

  Future<void> _sendOffline() async {
    if (api.isDemo || api.reviewing || !online) return;
    try {
      await api
          .heartbeat(pending: pendingCount, online: false)
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // la déconnexion ne doit jamais rester bloquée
    }
  }

  /// Fin de l'accès examinateur : aucune donnée d'essai ne reste pour le compte suivant.
  Future<void> _endReview() async {
    api.reviewing = false;
    await store.clearAccountData();
    _resetData();
    unawaited(refreshSites());
  }

  void _resetData() {
    queue = [];
    orders = [];
    sales = [];
    siteOrders = [];
    stock = _initialStock();
    equipment = _initialEquipment();
    restock = api.isDemo ? MockData.vendorRestock() : null;
    courses = _initialCourses();
    depots = _initialDepots();
    myBottle = api.isDemo ? MockData.myBottle : null;
  }

  /// Remet les données de démonstration à zéro.
  Future<void> resetDemo() async {
    api.reviewing = false;
    await store.clearAll();
    session = null;
    notifications = [];
    _demoEvent = 0;
    _siteDemo = 0;
    onboardingDone = false;
    _resetData();
    notifyListeners();
  }

  void setLanguage(String code) {
    appLanguage.value = code;
    store.writeLanguage(code);
  }

  void setSimulateOffline(bool v) {
    simulateOffline = v;
    notifyListeners();
    if (online) flush();
  }

  // File d'envoi ------------------------------------------------------
  Future<void> _enqueue(String type, Map<String, dynamic> payload,
      {String? id, bool urgent = false}) async {
    final action = PendingAction(
        id: id ?? newId(type),
        type: type,
        payload: payload,
        createdAt: DateTime.now());
    // Une urgence passe devant tout, sauf devant l'envoi déjà en cours.
    if (urgent) {
      queue.insert(syncing && queue.isNotEmpty ? 1 : 0, action);
    } else {
      queue.add(action);
    }
    if (!online) _hadOfflineWork = true;
    await _saveQueue();
    notifyListeners();
    if (online) unawaited(flush());
  }

  /// Envoie au back-office tout ce qui attend, dans l'ordre des scans.
  Future<void> flush() async {
    if (syncing || !online || queue.isEmpty || (!api.isDemo && session == null))
      return;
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
          await _saveQueue();
          break; // réseau instable : on réessaiera plus tard
        }
        // Déconnexion pendant l'envoi : la file sera relue à la prochaine connexion.
        if (queue.isEmpty || queue.first != action) break;
        queue.removeAt(0);
        sent++;
        _applySynced(action, refusal);
        await _saveQueue();
      }
      if (queue.isEmpty) {
        lastSync = DateTime.now();
        // Ce qui a été fait hors ligne vient d'arriver au dashboard.
        if (_hadOfflineWork && sent > 0) {
          _hadOfflineWork = false;
          notify(
              NotifKind.syncDone,
              tr('Envois synchronisés', 'Items synced'),
              tr('$sent action${sent > 1 ? 's' : ''} gardée${sent > 1 ? 's' : ''} sur le téléphone ${sent > 1 ? 'ont' : 'a'} été envoyée${sent > 1 ? 's' : ''} au dashboard.',
                  '$sent action${sent > 1 ? 's' : ''} saved on the phone ${sent > 1 ? 'have' : 'has'} been sent to the dashboard.'));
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
    if (a.payload['photoSkipped'] == true) {
      notify(
          NotifKind.info,
          tr('Photo non envoyée', 'Photo not sent'),
          tr('Votre signalement est parti sans la photo.', 'Your report was sent without the photo.'));
    }
    if (a.type == 'sale') {
      for (final s in sales) {
        if (s.id == a.id) {
          s.syncedAt = now;
          s.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
          s.rejectReason = refusal;
          if (refusal == null) {
            notify(
                NotifKind.saleDone,
                tr('Vente enregistrée', 'Sale saved'),
                tr('${s.bottleCode} · ${gnf(s.amount, withUnit: true)} reçue par le dashboard.',
                    '${s.bottleCode} · ${gnf(s.amount, withUnit: true)} received by the dashboard.'),
                ref: s.bottleCode,
                silent: true);
          } else {
            notify(
                NotifKind.saleRejected,
                tr('Vente refusée par le dashboard',
                    'Sale rejected by the dashboard'),
                '${s.bottleCode} : $refusal',
                ref: s.bottleCode);
          }
        }
      }
    } else if (a.type == 'order') {
      for (final o in orders) {
        if (o.ref == a.payload['ref']) {
          o.sync = refusal == null ? SyncStatus.synced : SyncStatus.rejected;
          if (refusal == null) {
            if (a.serverRef != null) _adoptServerRef(o, a.serverRef!);
            notify(
                NotifKind.orderConfirmed,
                tr('Commande confirmée', 'Order confirmed'),
                tr('Votre commande ${o.ref} (${o.format.label}) est bien reçue. Un livreur va vous être affecté.',
                    'Your order ${o.ref} (${o.format.label}) has been received. A driver will be assigned to you.'),
                ref: o.ref);
          } else {
            o.status = OrderStatus.cancelled;
            notify(NotifKind.orderCancelled,
                tr('Commande refusée', 'Order rejected'), '${o.ref} : $refusal',
                ref: o.ref);
          }
        }
      }
    } else if (a.type == 'cancel' && refusal != null) {
      // Le serveur refuse l'annulation (livreur déjà parti) : on remet l'état d'avant.
      for (final o in orders) {
        if (o.ref == a.payload['ref']) {
          o.status = OrderStatus.values.asNameMap()[a.payload['previous']] ??
              OrderStatus.assigned;
          notify(
              NotifKind.info,
              tr('Annulation impossible', 'Cancellation not possible'),
              '${o.ref} : $refusal',
              ref: o.ref);
        }
      }
    } else if (a.type == 'confirm' && refusal != null) {
      // Le dashboard n'a pas validé : la commande repasse « livrée » en attendant le dispatch.
      for (final o in orders) {
        if (o.ref == a.payload['ref'] && o.status == OrderStatus.closed)
          o.status = OrderStatus.delivered;
      }
      notify(NotifKind.info, tr('Bouteille à vérifier', 'Bottle to check'),
          '${a.payload['ref']} : $refusal',
          ref: a.payload['ref'] as String?);
    } else if (a.type == 'complaint') {
      if (refusal == null) {
        notify(
            NotifKind.info,
            tr('Signalement reçu', 'Report received'),
            tr('Votre signalement est arrivé chez blue energy.',
                'Your report has reached blue energy.'));
      } else {
        notify(NotifKind.info, tr('Signalement non envoyé', 'Report not sent'),
            tr('$refusal. Appelez-nous.', '$refusal. Please call us.'));
      }
    } else if (a.type == 'delivery' && refusal != null) {
      notify(
          NotifKind.courseFailed,
          tr('Livraison refusée par le dashboard',
              'Delivery rejected by the dashboard'),
          '${a.payload['ref']} : $refusal',
          ref: a.payload['ref'] as String?);
    }
  }

  /// Le serveur numérote les commandes : sa référence remplace la provisoire,
  /// y compris dans les envois qui attendent encore (annulation, confirmation).
  void _adoptServerRef(GasOrder o, String ref) {
    if (o.ref == ref) return;
    for (final a in queue) {
      if (a.payload['ref'] == o.ref) a.payload['ref'] = ref;
    }
    o.ref = ref;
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
    double? lat,
    double? lng,
  }) async {
    final ref = 'BLU-0${400 + orders.length + 12 + _rnd.nextInt(80)}';
    // En démonstration la référence suffit ; sur le serveur l'identifiant doit être unique.
    final clientRef = api.isDemo ? 'order-$ref' : newId('order');
    final o = GasOrder(
      ref: ref,
      clientRef: clientRef,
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
      notify(
          NotifKind.orderQueued,
          tr('Commande gardée sur le téléphone', 'Order kept on the phone'),
          tr('$ref sera envoyée dès le retour du réseau. Vous serez prévenu à sa confirmation.',
              '$ref will be sent when the network returns. You will be notified once it is confirmed.'),
          ref: ref);
    }
    await _enqueue(
        'order',
        {
          ...o.toJson(),
          ...type.serverJson(),
          'site': o.siteId,
          'phone': session?.phone,
          if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
        },
        id: clientRef);
    return o;
  }

  // Recharges ---------------------------------------------------------
  /// Recharges de gaz faites (livrées, retirées ou confirmées par le scan), de la plus récente
  /// à la plus ancienne. Le matériel acheté ou livré n'est pas une recharge.
  List<GasOrder> get refillsDone => (orders
      .where((o) =>
          o.type.isGas &&
          (o.status == OrderStatus.delivered || o.status == OrderStatus.closed))
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));

  /// Historique : toutes les commandes passées sauf celle en cours, la plus récente d'abord.
  List<GasOrder> get refillHistory {
    final active = activeOrder;
    return orders.where((o) => o != active).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  GasOrder? get lastRefill => refillsDone.firstOrNull;

  int get refillsSpent => refillsDone.fold(0, (sum, o) => sum + o.total);

  /// Format habituel : celui de la dernière recharge, sinon 12,5 kg.
  BottleFormat get usualFormat => lastRefill?.format ?? BottleFormat.kg12;

  /// Jours entre deux recharges en moyenne (au moins deux recharges).
  int? get refillEveryDays {
    final d = refillsDone;
    if (d.length < 2) return null;
    final span =
        d.first.createdAt.difference(d.last.createdAt).inMinutes / 1440;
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
        o.bottleCode =
            o.format == BottleFormat.kg6 ? 'BLU-06K-001377' : 'BLU-12K-004587';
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
    if (next == OrderStatus.delivered && o.type.isEquipment)
      next = OrderStatus.closed;
    o.driverName ??= 'Mamadou Diallo';
    if (next == OrderStatus.prepared) {
      o.bottleCode =
          o.format == BottleFormat.kg6 ? 'BLU-06K-001377' : 'BLU-12K-004587';
    }
    if (next == OrderStatus.delivered && o.type.isGas)
      o.weighed = o.format.weight;
    onOrderStatus(o, next);
  }

  /// Applique un nouveau statut de commande (reçu du dashboard) et prévient le client.
  void onOrderStatus(GasOrder o, OrderStatus next) {
    o.status = next;
    store.writeOrders(orders);
    switch (next) {
      case OrderStatus.assigned:
        notify(
            NotifKind.orderAssigned,
            tr('Livreur affecté', 'Driver assigned'),
            tr('${o.driverName ?? 'Un livreur'} va préparer votre commande ${o.ref}.',
                '${o.driverName ?? 'A driver'} is going to prepare your order ${o.ref}.'),
            ref: o.ref);
      case OrderStatus.prepared:
        if (o.type.isPurchase) {
          notify(
              NotifKind.orderPrepared,
              tr('Commande prête à retirer', 'Order ready for pickup'),
              tr('${o.type.what(o.format)} vous attend au point de vente. Présentez le numéro ${o.ref}.',
                  '${o.type.what(o.format)} is waiting for you at the point of sale. Show number ${o.ref}.'),
              ref: o.ref);
        } else if (o.type.isEquipment) {
          notify(
              NotifKind.orderPrepared,
              tr('Matériel préparé', 'Equipment prepared'),
              tr('${o.type.what(o.format)} est prêt à partir.',
                  '${o.type.what(o.format)} is ready to leave.'),
              ref: o.ref);
        } else {
          notify(
              NotifKind.orderPrepared,
              tr('Bouteille préparée', 'Bottle prepared'),
              tr('Votre ${o.format.label}${o.bottleCode == null ? '' : ' (${o.bottleCode})'} est prête à partir.',
                  'Your ${o.format.label}${o.bottleCode == null ? '' : ' (${o.bottleCode})'} is ready to leave.'),
              ref: o.ref);
        }
      case OrderStatus.onTheWay:
        notify(
            NotifKind.orderOnTheWay,
            tr('Votre livreur est en route', 'Your driver is on the way'),
            tr('${o.driverName ?? 'Le livreur'} arrive vers ${hhmm(o.createdAt.add(const Duration(minutes: 90)))}. Gardez votre téléphone près de vous.',
                '${o.driverName ?? 'The driver'} will arrive around ${hhmm(o.createdAt.add(const Duration(minutes: 90)))}. Keep your phone close.'),
            ref: o.ref);
      case OrderStatus.delivered:
        notify(
            NotifKind.orderDelivered,
            tr('Livraison effectuée', 'Delivery made'),
            o.type.isGas
                ? tr(
                    'Bouteille pesée : ${kg(o.weighed ?? o.format.weight)}. Scannez la collerette pour confirmer.',
                    'Bottle weighed: ${kg(o.weighed ?? o.format.weight)}. Scan the collar to confirm.')
                : tr(
                    '${o.type.what(o.format)} est livré. Vérifiez la pièce avant de signer.',
                    '${o.type.what(o.format)} has been delivered. Check the part before signing.'),
            ref: o.ref);
      case OrderStatus.closed:
        notify(
            NotifKind.orderClosed,
            tr('Merci !', 'Thank you!'),
            tr('Livraison de ${o.ref} confirmée. Votre reçu est dans l\'application.',
                'Delivery of ${o.ref} confirmed. Your receipt is in the app.'),
            ref: o.ref,
            silent: true);
      case OrderStatus.failed:
        notify(
            NotifKind.orderFailed,
            tr('Livraison non aboutie', 'Delivery not completed'),
            tr('Nous n\'avons pas pu vous livrer ${o.ref}. Le dispatch vous rappelle pour reprogrammer.',
                'We could not deliver ${o.ref}. Dispatch will call you to reschedule.'),
            ref: o.ref);
      case OrderStatus.cancelled:
        notify(
            NotifKind.orderCancelled,
            tr('Commande annulée', 'Order cancelled'),
            tr('Votre commande ${o.ref} est annulée. Aucun paiement n\'est demandé.',
                'Your order ${o.ref} is cancelled. No payment is due.'),
            ref: o.ref,
            silent: true);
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
    await _enqueue('confirm',
        {'ref': o.ref, 'bottle': o.scannedBottle, 'expected': o.bottleCode},
        id: 'confirm-${o.ref}');
  }

  /// Signalement d'un client (poids, fuite…). Gardé sur le téléphone tant que le réseau manque.
  /// [type] est la valeur du serveur ; une fuite ('fuite') est une urgence.
  /// [photo] : image JPEG en base64, gardée avec le signalement jusqu'à son envoi.
  Future<void> reportProblem(
          {required String type,
          required String description,
          GasOrder? order,
          String? photo}) =>
      _enqueue(
          'complaint',
          {
            'type': type,
            'description': description,
            'ref': order?.ref,
            if (photo != null) 'photo': photo,
          },
          urgent: type == 'fuite');

  /// Le client a scanné une autre bouteille que celle de sa commande : signalement au dashboard.
  /// La commande reste « livrée » tant que le dispatch n'a pas tranché.
  Future<void> reportWrongBottle(GasOrder o, String scanned) async {
    o.scannedBottle = scanned.trim().toUpperCase();
    await store.writeOrders(orders);
    notify(
        NotifKind.info,
        tr('Signalement envoyé', 'Report sent'),
        tr('${o.ref} : la bouteille scannée (${o.scannedBottle}) ne correspond pas à votre commande. Le dispatch vous rappelle.',
            '${o.ref}: the scanned bottle (${o.scannedBottle}) does not match your order. Dispatch will call you back.'),
        ref: o.ref,
        silent: true);
    await _enqueue('confirm',
        {'ref': o.ref, 'bottle': o.scannedBottle, 'expected': o.bottleCode},
        id: 'confirm-${o.ref}-${o.scannedBottle}');
    notifyListeners();
  }

  /// Prépare le paiement en ligne d'une commande : renvoie l'adresse de la page Chap Chap Pay
  /// à ouvrir, ou null en démonstration (le paiement est alors simulé).
  /// Lève [ApiException] avec un message lisible si la commande n'est pas payable maintenant.
  Future<String?> startOnlinePayment(GasOrder o) async {
    if (api.isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 700));
      o.paid = true;
      await store.writeOrders(orders);
      notifyListeners();
      return null;
    }
    if (!online)
      throw ApiException(tr('Pas de réseau : réessayez à la reconnexion',
          'No network: try again when you are back online'));
    // La commande doit d'abord être arrivée sur le serveur.
    if (o.sync == SyncStatus.pending) await flush();
    if (o.sync == SyncStatus.pending || o.clientRef == null) {
      throw ApiException(tr(
          'Votre commande n’est pas encore envoyée. Réessayez dans un instant.',
          'Your order has not been sent yet. Try again in a moment.'));
    }
    return api.createPayment(o.clientRef!);
  }

  /// Livraison terminée et pas encore notée.
  bool canRate(GasOrder o) =>
      (o.status == OrderStatus.delivered || o.status == OrderStatus.closed) &&
      o.rating == null &&
      (api.isDemo || o.ratingOpen);

  /// Envoie la note (1 à 5) ; lève [ApiException] avec un message à montrer au client.
  Future<void> rateOrder(GasOrder o, int stars, String comment) async {
    if (!api.isDemo && !online) {
      throw ApiException(tr('Pas de réseau : réessayez à la reconnexion',
          'No network: try again when you are back online'));
    }
    final text = comment.trim();
    await api.rateOrder(o.ref, stars, text);
    o.rating = stars;
    o.ratingComment = text.isEmpty ? null : text;
    await store.writeOrders(orders);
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
        // Une référence provisoire ne désigne rien sur le serveur : tant que la commande
        // n'est pas envoyée, seul son identifiant d'envoi compte.
        final matches = orders.where((o) =>
            (o.clientRef ?? 'order-${o.ref}') == key ||
            (o.ref == r['ref'] &&
                (api.isDemo || o.sync != SyncStatus.pending)));
        if (matches.isEmpty) {
          // Recharge faite d'un autre téléphone ou par WhatsApp : elle rejoint l'historique.
          // Seules les livraisons terminées sont reprises, jamais une commande en cours.
          final done = orderStatusFromServer(r['status'] as String?);
          if (r['ref'] is String &&
              (done == OrderStatus.delivered || done == OrderStatus.closed)) {
            orders.add(GasOrder.fromServer(r));
            orders.sort((a, b) => a.createdAt.compareTo(b.createdAt));
            changed = true;
          }
          continue;
        }
        final o = matches.first;
        if (r['ref'] is String && o.ref != r['ref']) {
          _adoptServerRef(o, r['ref'] as String);
          changed = true;
        }
        final next = orderStatusFromServer(r['status'] as String?);
        final bottle = r['bottle'] as String?;
        final weight = (r['weighed_kg'] as num?)?.toDouble();
        final driver = r['driver'] as String?;
        // Une confirmation déjà faite sur le téléphone ne revient pas en arrière.
        final status =
            (o.status == OrderStatus.closed && next == OrderStatus.delivered)
                ? o.status
                : next;
        if (o.status != status ||
            (bottle != null && o.bottleCode != bottle) ||
            (weight != null && o.weighed != weight) ||
            (driver != null && o.driverName != driver)) {
          o.status = status;
          if (bottle != null) o.bottleCode = bottle;
          if (weight != null) o.weighed = weight;
          if (driver != null) o.driverName = driver;
          changed = true;
        }
        if (r.containsKey('client_rating')) {
          final rating = (r['client_rating'] as num?)?.toInt();
          final comment = r['client_comment'] as String?;
          if (!o.ratingOpen || o.rating != rating || o.ratingComment != comment) {
            o.ratingOpen = true;
            o.rating = rating;
            o.ratingComment = comment;
            changed = true;
          }
        }
        if (r['paid'] == true && !o.paid) {
          o.paid = true;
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
    final waiting =
        queue.indexWhere((a) => a.type == 'order' && a.payload['ref'] == o.ref);
    onOrderStatus(o, OrderStatus.cancelled);
    if (waiting >= 0) {
      queue.removeAt(waiting);
      await _saveQueue();
      notifyListeners();
      return;
    }
    await _enqueue('cancel', {'ref': o.ref, 'previous': previous.name},
        id: 'cancel-${o.ref}');
  }

  // ================= ESPACE LIVREUR ==================================
  int get deliveredToday =>
      (api.isDemo ? 7 : 0) + courses.where((c) => c.status == 'done').length;
  int get coursesTodo =>
      courses.where((c) => c.status != 'done' && c.status != 'failed').length;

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
    notify(
        NotifKind.courseDone,
        tr('Course clôturée', 'Run closed'),
        tr('${c.ref} · ${c.clientName}${c.weight == null ? '' : ' · ${kg(c.weight!)}'}. Livraison enregistrée.',
            '${c.ref} · ${c.clientName}${c.weight == null ? '' : ' · ${kg(c.weight!)}'}. Delivery recorded.'),
        ref: c.ref,
        silent: true);
    notifyListeners();
    await _enqueue(
        'delivery',
        {
          'ref': c.ref,
          'bottle': c.bottleCode,
          'weight': c.weight,
          'safety': c.safety,
          'payment': c.payment.name,
          'empty': emptyCode,
          'at': DateTime.now().toIso8601String(),
        },
        id: 'delivery-${c.ref}');
  }

  /// Livraison de matériel à remplacer : pas de bouteille ni de pesée, le livreur remet la pièce.
  Future<void> deliverEquipment(Course c) async {
    c.receiptSent = true;
    c.status = 'done';
    c.closedAt = DateTime.now();
    notify(
        NotifKind.courseDone,
        tr('Livraison de matériel faite', 'Equipment delivery done'),
        tr('${c.ref} · ${c.clientName} : ${c.type.what(c.format)} remis. Livraison enregistrée.',
            '${c.ref} · ${c.clientName}: ${c.type.what(c.format)} handed over. Delivery recorded.'),
        ref: c.ref,
        silent: true);
    notifyListeners();
    await _enqueue(
        'delivery',
        {
          'ref': c.ref,
          'kind': 'materiel',
          'payment': c.payment.name,
          'at': DateTime.now().toIso8601String(),
        },
        id: 'delivery-${c.ref}');
  }

  void failCourse(Course c, String reason) {
    c.status = 'failed';
    c.closedAt = DateTime.now();
    notify(
        NotifKind.courseFailed,
        tr('Course renvoyée au dispatch', 'Run sent back to dispatch'),
        '${c.ref} · ${c.clientName} : ${trv(reason)}',
        ref: c.ref,
        silent: true);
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

  String _openSignature() =>
      depots.map((d) => '${d.id}:${d.open ? 1 : 0}').join(',');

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
        saved[d.id] == null
            ? d
            : d.copyWith(opensMin: saved[d.id]![0], closesMin: saved[d.id]![1]),
    ];
    _openSig = _openSignature();
  }

  /// Le vendeur règle ses heures d'ouverture et de fermeture : le statut Ouvert / Fermé de son
  /// point de vente suit ces heures, pour lui comme pour les clients. Retourne false si les heures
  /// sont identiques.
  Future<bool> setSiteHours(int opensMin, int closesMin) async {
    if (opensMin == closesMin) return false;
    if (!depots.any((d) => d.id == siteId)) depots = [...depots, site];
    depots = [
      for (final d in depots)
        d.id == siteId
            ? d.copyWith(opensMin: opensMin, closesMin: closesMin)
            : d,
    ];
    final saved = store.readSiteHours()..[siteId] = [opensMin, closesMin];
    await store.writeSiteHours(saved);
    _openSig = _openSignature();
    notifyListeners();
    await _enqueue(
        'hours',
        {
          'site': siteId,
          'open': Depot.clock(opensMin),
          'close': Depot.clock(closesMin)
        },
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
      final known = {for (final d in depots) d.id: d};
      depots = [
        for (final j in list)
          () {
            final old = known[j['code']];
            final d = Depot.fromServer(j, known: old);
            // Horaires réglés ici et pas encore envoyés : ils restent prioritaires.
            if (d == null || old == null || !pendingMine || d.id != siteId) return d;
            return d.copyWith(opensMin: old.opensMin, closesMin: old.closesMin);
          }(),
      ].whereType<Depot>().toList();
      await store.writeSites(depots);
      await _readPosition();
      _applyDistances();
      _openSig = _openSignature();
      notifyListeners();
    } catch (_) {
      // réseau instable : on réessaiera
    }
  }

  // ================= ESPACE VENDEUR ==================================
  String get siteId => session?.siteId ?? 'taouyah';

  Depot get site =>
      depots.where((d) => d.id == siteId).firstOrNull ??
      // Liste pas encore reçue (première ouverture hors ligne).
      Depot(
          id: siteId,
          name: tr('Mon point de vente', 'My sales point'),
          isRelay: false,
          address: '',
          stock6: 0,
          stock12: 0,
          opensMin: 7 * 60,
          closesMin: 20 * 60);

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

  int get pendingSales =>
      sales.where((s) => s.sync == SyncStatus.pending).length;

  int get revenueToday => salesToday
      .where((s) => s.sync != SyncStatus.rejected)
      .fold(0, (sum, s) => sum + s.amount);

  int revenueBy(bool Function(PaymentMethod) test) => salesToday
      .where((s) => s.sync != SyncStatus.rejected && test(s.payment))
      .fold(0, (sum, s) => sum + s.amount);

  int get emptiesToday =>
      salesToday.where((s) => s.type == SaleType.exchange).length;

  /// Vérifie une bouteille scannée avant la vente.
  /// Retourne un message d'erreur bloquant, ou null si la vente est possible.
  String? checkSaleBottle(String code) {
    final c = code.trim().toUpperCase();
    final f = formatFromCode(c);
    if (f == null)
      return tr('Ce QR n\'est pas une collerette blue energy.',
          'This QR code is not a blue energy collar.');
    if (sales.any((s) => s.bottleCode == c && s.sync != SyncStatus.rejected)) {
      return tr('Cette bouteille a déjà été vendue.',
          'This bottle has already been sold.');
    }
    if (stock.full(f) <= 0)
      return tr('Plus de bouteille ${f.label} pleine en stock.',
          'No full ${f.label} bottle left in stock.');
    return null;
  }

  /// La bouteille n'est pas connue du stock du site : vente possible,
  /// mais contrôlée par le dashboard à la synchronisation.
  bool isUnknownForSite(String code) =>
      !stock.fullSerials.contains(code.trim().toUpperCase());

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
      customerName: (customerName == null || customerName.trim().isEmpty)
          ? null
          : customerName.trim(),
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
      notify(
          NotifKind.lowStock,
          tr('Stock bas · ${f.label}', 'Low stock · ${f.label}'),
          tr('${stock.full(f)} pleine(s) restante(s), seuil ${stock.threshold(f)}. Demandez un réassort.',
              '${stock.full(f)} full left, threshold ${stock.threshold(f)}. Request a restock.'));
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
  List<SiteOrder> get siteOrdersOpen => siteOrders.where((o) => o.open).toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  /// Clients du site : commandes + achats au comptoir regroupés par numéro.
  /// Une vente sans numéro de client ne crée pas de fiche.
  List<SiteClient> get siteClients {
    final byPhone = <String, SiteClient>{};
    String key(String p) => p
        .replaceAll(RegExp(r'[^0-9]'), '')
        .replaceFirst(RegExp(r'^224(?=\d{9}$)'), '');
    SiteClient entry(String phone, String? name) {
      final k = key(phone);
      final c = byPhone.putIfAbsent(k, () => SiteClient(phone: k, name: ''));
      if (name != null && name.trim().isNotEmpty && c.name.isEmpty)
        c.name = name.trim();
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
      if (c.name.isEmpty)
        c.name = tr('Client +224 ${c.phone}', 'Customer +224 ${c.phone}');
      c.orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      c.sales.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
    }
    return byPhone.values.toList()
      ..sort((a, b) => (b.lastActivity ?? DateTime(2000))
          .compareTo(a.lastActivity ?? DateTime(2000)));
  }

  /// Applique un nouveau statut reçu du dashboard et prévient le vendeur.
  /// [force] : annonce aussi un statut déjà en place (nouvelle commande « reçue »).
  void onSiteOrderStatus(SiteOrder o, OrderStatus next, {bool force = false}) {
    if (o.status == next && !force) return;
    o.status = next;
    if (next == OrderStatus.assigned) o.driverName ??= 'Mamadou Diallo';
    if (next == OrderStatus.delivered || next == OrderStatus.closed)
      o.deliveredAt ??= DateTime.now();
    final (title, body) = switch (next) {
      OrderStatus.assigned => (
          tr('Livreur affecté', 'Driver assigned'),
          tr('${o.ref} : ${o.driverName ?? 'un livreur'} prend la commande de ${o.clientName}.',
              '${o.ref}: ${o.driverName ?? 'a driver'} is taking ${o.clientName}’s order.')
        ),
      OrderStatus.prepared => o.type.isPurchase
          ? (
              tr('Commande à remettre', 'Order to hand over'),
              tr('${o.ref} : ${o.type.what(o.format)} est prêt pour ${o.clientName}, qui vient le retirer.',
                  '${o.ref}: ${o.type.what(o.format)} is ready for ${o.clientName}, who will pick it up.')
            )
          : (
              tr('Commande préparée', 'Order prepared'),
              tr('${o.ref} : ${o.type.isGas ? 'la bouteille ${o.format.label}' : o.type.what(o.format)} de ${o.clientName} est prête.',
                  '${o.ref}: ${o.clientName}’s ${o.type.isGas ? '${o.format.label} bottle' : o.type.what(o.format)} is ready.')
            ),
      OrderStatus.onTheWay => (
          tr('Commande en route', 'Order on the way'),
          tr('${o.ref} : ${o.driverName ?? 'le livreur'} est parti chez ${o.clientName}.',
              '${o.ref}: ${o.driverName ?? 'the driver'} has left for ${o.clientName}.')
        ),
      OrderStatus.delivered || OrderStatus.closed => o.type.isPurchase
          ? (
              tr('Commande remise', 'Order handed over'),
              tr('${o.ref} : ${o.clientName} a retiré ${o.type.what(o.format)}.',
                  '${o.ref}: ${o.clientName} picked up ${o.type.what(o.format)}.')
            )
          : (
              tr('Commande livrée', 'Order delivered'),
              tr('${o.ref} : ${o.clientName} est livré(e).',
                  '${o.ref}: ${o.clientName} has received the delivery.')
            ),
      OrderStatus.cancelled => (
          tr('Commande annulée', 'Order cancelled'),
          tr('${o.ref} : ${o.clientName} a annulé sa commande.',
              '${o.ref}: ${o.clientName} cancelled the order.')
        ),
      OrderStatus.failed => (
          tr('Livraison non aboutie', 'Delivery not completed'),
          tr('${o.ref} : la livraison chez ${o.clientName} n\'a pas abouti.',
              '${o.ref}: the delivery to ${o.clientName} was not completed.')
        ),
      OrderStatus.received => (
          tr('Commande reçue', 'Order received'),
          '${o.ref} · ${o.type.label} : ${o.clientName}, ${o.type.what(o.format)}.'
        ),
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
        if (e.id == o.type.itemCode)
          e.quantity = (e.quantity - o.type.qty).clamp(0, 1 << 30);
      }
      await store.writeEquipment(equipment);
    }
    await _enqueue(
        'handover',
        {
          'ref': o.ref,
          'kind': o.type.serverJson()['kind'],
          'item': o.type.itemCode,
          'qty': o.type.qty
        },
        id: 'handover-${o.ref}');
  }

  /// Démonstration : fait avancer une commande du site d'une étape, ou en reçoit une nouvelle.
  void simulateSiteOrder() {
    const path = [
      OrderStatus.received,
      OrderStatus.assigned,
      OrderStatus.prepared,
      OrderStatus.onTheWay,
      OrderStatus.delivered
    ];
    final open = siteOrdersOpen
        .where((o) => o.type.isDelivery && o.step >= 0 && o.step < 4)
        .toList();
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
    if (r == null)
      return tr('Aucun réassort en cours.', 'No restock in progress.');
    final c = code.trim().toUpperCase();
    if (!r.expected.contains(c))
      return tr(
          'Bouteille absente du bon ${r.ref}.', 'Bottle not on note ${r.ref}.');
    if (r.scanned.contains(c)) return tr('Déjà scannée.', 'Already scanned.');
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
        missing == 0
            ? tr('Réassort réceptionné', 'Restock received')
            : tr('Réassort incomplet', 'Incomplete restock'),
        missing == 0
            ? tr(
                '${r.ref} · ${r.scanned.length} bouteilles ${r.format.label} ajoutées au stock.',
                '${r.ref} · ${r.scanned.length} × ${r.format.label} bottles added to stock.')
            : tr(
                '${r.ref} · ${r.scanned.length} reçues, $missing manquante(s) signalée(s) au dépôt.',
                '${r.ref} · ${r.scanned.length} received, $missing missing and reported to the depot.'),
        ref: r.ref,
        silent: true);
    stock.addFull(r.format, r.scanned.length);
    stock.fullSerials.addAll(r.scanned);
    final emptiesBack = stock.empty(r.format);
    stock.addEmpty(r.format, -emptiesBack);
    await store.writeStock(stock);
    await _enqueue(
        'restock',
        {
          'ref': r.ref,
          'site': siteId,
          'received': r.scanned.toList(),
          'missing': r.expected.where((e) => !r.scanned.contains(e)).toList(),
          'emptiesReturned': emptiesBack,
          'at': DateTime.now().toIso8601String(),
        },
        id: 'restock-${r.ref}');
    restock = null;
    notifyListeners();
  }

  Future<void> requestRestock(BottleFormat f, int qty) {
    notify(
        NotifKind.restockRequested,
        tr('Demande de réassort envoyée', 'Restock request sent'),
        tr('$qty bouteilles ${f.label} demandées au dépôt. Vous serez prévenu quand le réassort part.',
            '$qty × ${f.label} bottles requested from the depot. You will be notified when the restock leaves.'),
        silent: true);
    return _enqueue('restock',
        {'request': true, 'site': siteId, 'format': f.name, 'qty': qty});
  }

  Future<void> requestEquipment(String item, int qty) async {
    if (item.trim().isEmpty || qty < 1) throw ArgumentError();
    // The equipment inbox also handles faults. Only a matching equipment
    // code marks an asset faulty, so send a request label instead.
    await _enqueue('restock', {
      'equipment': 'Demande de matériel',
      'site': siteId,
      'note': '$qty × ${item.trim()}',
      'qty': qty,
    });
    notify(NotifKind.restockRequested,
        tr('Demande de matériel', 'Equipment request'),
        '$qty × ${trv(item.trim())}', silent: true);
  }

  Future<void> reportEquipment(Equipment e, String note) async {
    e.ok = false;
    await store.writeEquipment(equipment);
    notify(
        NotifKind.equipmentReported,
        tr('Signalement transmis', 'Report sent'),
        tr('${e.name}${note.isEmpty ? '' : ' : $note'}. Le dashboard est prévenu.',
            '${trv(e.name)}${note.isEmpty ? '' : ': $note'}. The dashboard has been alerted.'),
        silent: true);
    await _enqueue(
        'restock', {'equipment': e.id, 'site': siteId, 'note': note});
  }

  Future<void> sellAccessory(Equipment e) async {
    if (e.quantity <= 0) return;
    final wasLow = e.low;
    e.quantity--;
    await store.writeEquipment(equipment);
    if (!wasLow && e.low) {
      notify(
          NotifKind.lowStock,
          tr('Stock bas · ${e.name}', 'Low stock · ${trv(e.name)}'),
          tr('${e.quantity} en stock, seuil ${e.threshold}. Pensez à le demander au prochain réassort.',
              '${e.quantity} in stock, threshold ${e.threshold}. Remember to ask for it at the next restock.'));
    }
    await _enqueue('sale', {
      'accessory': e.id,
      'site': siteId,
      'at': DateTime.now().toIso8601String()
    });
  }

  Future<void> closeDay() {
    notify(
        NotifKind.dayClosed,
        tr('Journée clôturée', 'Day closed'),
        tr('${salesToday.length} vente(s) · ${gnf(revenueToday, withUnit: true)}. Le bilan est envoyé au dashboard.',
            '${salesToday.length} sale(s) · ${gnf(revenueToday, withUnit: true)}. The summary is sent to the dashboard.'),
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
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget
              as AppScope)
          .notifier!;
}
