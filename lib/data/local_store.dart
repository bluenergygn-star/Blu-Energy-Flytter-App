import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Stockage local sur le téléphone : tout ce qui doit survivre à une coupure
/// de réseau ou à un redémarrage (session, ventes, commandes, file d'envoi).
class LocalStore {
  LocalStore(this._prefs);

  final SharedPreferences _prefs;

  static Future<LocalStore> open() async =>
      LocalStore(await SharedPreferences.getInstance());

  static const _kSession = 'session';
  static const _kOnboarding = 'onboarding_done';
  static const _kQueue = 'pending_actions';
  static const _kSales = 'vendor_sales';
  static const _kStock = 'vendor_stock';
  static const _kEquipment = 'vendor_equipment';
  static const _kOrders = 'client_orders';
  static const _kSiteOrders = 'vendor_site_orders';
  static const _kSiteHours = 'site_hours';
  static const _kSites = 'sites';

  // Session ------------------------------------------------------------
  UserSession? readSession() {
    final s = _prefs.getString(_kSession);
    if (s == null) return null;
    try {
      return UserSession.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeSession(UserSession? s) async {
    if (s == null) {
      await _prefs.remove(_kSession);
    } else {
      await _prefs.setString(_kSession, jsonEncode(s.toJson()));
    }
  }

  // Présentation de premier lancement ------------------------------------
  bool get onboardingDone => _prefs.getBool(_kOnboarding) ?? false;
  Future<void> writeOnboardingDone(bool v) => _prefs.setBool(_kOnboarding, v);

  // Langue de l'application ('fr' ou 'en') --------------------------------
  String? get language => _prefs.getString('language');
  Future<void> writeLanguage(String code) => _prefs.setString('language', code);

  // File d'envoi : une par compte avec le vrai serveur ([owner]) --------------
  List<PendingAction> readQueue([String? owner]) => _readList(_queueKey(owner), PendingAction.fromJson);
  Future<void> writeQueue(List<PendingAction> q, [String? owner]) =>
      _writeList(_queueKey(owner), q.map((e) => e.toJson()).toList());
  String _queueKey(String? owner) => owner == null ? _kQueue : '${_kQueue}_$owner';

  // Données gardées sur le téléphone : à qui appartiennent-elles ? -------------
  String? get dataOwner => _prefs.getString('data_owner');
  Future<void> writeDataOwner(String owner) => _prefs.setString('data_owner', owner);

  /// Efface les données d'un compte (changement de numéro sur le même téléphone).
  /// Les files d'envoi propres à chaque compte sont conservées.
  Future<void> clearAccountData() async {
    for (final k in [_kSales, _kStock, _kEquipment, _kOrders, _kSiteOrders, _kSiteHours, 'workspace', _kQueue]) {
      await _prefs.remove(k);
    }
  }

  // Dernière réponse de `my_workspace`, pour travailler hors ligne -------------
  Map<String, dynamic>? readWorkspace() {
    final s = _prefs.getString('workspace');
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> writeWorkspace(Map<String, dynamic> w) => _prefs.setString('workspace', jsonEncode(w));

  // Vendeur ------------------------------------------------------------
  List<Sale> readSales() => _readList(_kSales, Sale.fromJson);
  Future<void> writeSales(List<Sale> s) =>
      _writeList(_kSales, s.map((e) => e.toJson()).toList());

  SiteStock? readStock() {
    final s = _prefs.getString(_kStock);
    if (s == null) return null;
    try {
      return SiteStock.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> writeStock(SiteStock s) =>
      _prefs.setString(_kStock, jsonEncode(s.toJson()));

  List<Equipment> readEquipment() => _readList(_kEquipment, Equipment.fromJson);
  Future<void> writeEquipment(List<Equipment> e) =>
      _writeList(_kEquipment, e.map((x) => x.toJson()).toList());

  // Client -------------------------------------------------------------
  List<GasOrder> readOrders() => _readList(_kOrders, GasOrder.fromJson);
  Future<void> writeOrders(List<GasOrder> o) =>
      _writeList(_kOrders, o.map((x) => x.toJson()).toList());

  // Adresses de livraison : une liste par numéro de téléphone
  List<SavedAddress> readAddresses(String owner) => _readList('addresses_$owner', SavedAddress.fromJson);
  Future<void> writeAddresses(String owner, List<SavedAddress> a) =>
      _writeList('addresses_$owner', a.map((e) => e.toJson()).toList());

  // Prix du matériel (publics), gardés pour le hors ligne
  List<Map<String, dynamic>> readEquipmentPrices() => _readList('equipment_prices', (j) => j);
  Future<void> writeEquipmentPrices(List<Map<String, dynamic>> p) => _writeList('equipment_prices', p);

  // Vendeur : commandes de clients rattachées au site
  List<SiteOrder> readSiteOrders() => _readList(_kSiteOrders, SiteOrder.fromJson);
  Future<void> writeSiteOrders(List<SiteOrder> o) =>
      _writeList(_kSiteOrders, o.map((x) => x.toJson()).toList());

  // Horaires d'ouverture réglés par les vendeurs : {idSite: [ouverture, fermeture]} en minutes
  // Points de vente reçus du serveur (information publique, gardée hors ligne)
  List<Depot> readSites() {
    final raw = _prefs.getString(_kSites);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => Depot.fromServer(e as Map<String, dynamic>))
          .whereType<Depot>()
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> writeSites(List<Depot> sites) =>
      _prefs.setString(_kSites, jsonEncode(sites.map((d) => d.toJson()).toList()));

  Map<String, List<int>> readSiteHours() {
    final raw = _prefs.getString(_kSiteHours);
    if (raw == null) return {};
    try {
      return (jsonDecode(raw) as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, (v as List).map((e) => e as int).toList()));
    } catch (_) {
      return {};
    }
  }

  Future<void> writeSiteHours(Map<String, List<int>> h) => _prefs.setString(_kSiteHours, jsonEncode(h));

  // Notifications : une liste par numéro de téléphone ----------------------
  List<AppNotification> readNotifications(String owner) =>
      _readList('notifications_$owner', AppNotification.fromJson);
  Future<void> writeNotifications(String owner, List<AppNotification> n) =>
      _writeList('notifications_$owner', n.map((e) => e.toJson()).toList());

  /// Les notifications de bienvenue ne sont créées qu'à la première connexion.
  bool welcomed(String owner) => _prefs.getBool('welcomed_$owner') ?? false;
  Future<void> setWelcomed(String owner) => _prefs.setBool('welcomed_$owner', true);

  /// Date de la dernière notification reçue du serveur (pour ne demander que les nouvelles).
  String? readNotifCursor(String owner) => _prefs.getString('notif_cursor_$owner');
  Future<void> writeNotifCursor(String owner, String iso) =>
      _prefs.setString('notif_cursor_$owner', iso);

  Future<void> clearAll() => _prefs.clear();

  // Outils -------------------------------------------------------------
  List<T> _readList<T>(String key, T Function(Map<String, dynamic>) f) {
    final s = _prefs.getString(key);
    if (s == null) return <T>[];
    try {
      return (jsonDecode(s) as List<dynamic>)
          .map((e) => f(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return <T>[];
    }
  }

  Future<void> _writeList(String key, List<Map<String, dynamic>> data) =>
      _prefs.setString(key, jsonEncode(data));
}
