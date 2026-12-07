import '../core/i18n.dart';
import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Accès à l'API unique du back-office (même base que le dashboard).
///
/// Sans URL configurée, l'application tourne en mode démonstration :
/// les réponses sont simulées localement.
/// Pour brancher le vrai serveur :
///   flutter run --dart-define=API_URL=https://api.blue-energy.gn
class ApiClient {
  ApiClient({String? baseUrl})
      : baseUrl = baseUrl ?? const String.fromEnvironment('API_URL');

  final String baseUrl;
  String? token;

  bool get isDemo => baseUrl.isEmpty;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token != null) 'Authorization': 'Bearer $token',
      };

  Uri _u(String path) => Uri.parse('$baseUrl$path');

  /// Envoie le code SMS de connexion.
  Future<void> requestOtp(String phone) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return;
    }
    final r = await http
        .post(_u('/auth/otp'), headers: _headers, body: jsonEncode({'phone': phone}))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) throw ApiException(tr('Envoi du code impossible', 'Could not send the code'));
  }

  /// Vérifie le code. C'est le serveur qui décide du rôle du compte.
  Future<UserSession> verifyOtp(String phone, String code) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (code.length != 4) throw ApiException(tr('Code incorrect', 'Wrong code'));
      return _demoAccount(phone);
    }
    final r = await http
        .post(_u('/auth/verify'),
            headers: _headers, body: jsonEncode({'phone': phone, 'code': code}))
        .timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) throw ApiException(tr('Code incorrect', 'Wrong code'));
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    // Un numéro = une seule catégorie, décidée par le serveur. Le personnel du dashboard
    // (admin, dispatch…) n'a pas d'espace dans l'application.
    final role = roleFromServer(j['role']);
    if (role == null) {
      throw ApiException(tr('Ce numéro n\'a pas d\'espace dans l\'application. '
          'Contactez blue energy.', 'This number has no space in the app. Contact blue energy.'));
    }
    if (role == Role.vendor && (j['siteId'] ?? j['site_id']) == null) {
      throw ApiException(tr('Ce compte vendeur n\'est rattaché à aucun point de vente. '
          'Contactez blue energy.', 'This seller account is not attached to any point of sale. Contact blue energy.'));
    }
    return UserSession.fromJson({'phone': phone, ...j});
  }

  /// Comptes de démonstration :
  ///  - numéro commençant par 66 → livreur (Mamadou Diallo)
  ///  - numéro commençant par 65 → vendeur (Saran Keïta, Relais Taouyah)
  ///  - autre numéro → client (Aïssatou Bah)
  UserSession _demoAccount(String phone) {
    final p = phone.replaceAll(' ', '');
    if (p.startsWith('66')) {
      return UserSession(
          phone: phone, name: 'Mamadou Diallo', role: Role.driver, token: 'demo');
    }
    if (p.startsWith('65')) {
      return UserSession(
          phone: phone,
          name: 'Saran Keïta',
          role: Role.vendor,
          token: 'demo',
          siteId: 'taouyah');
    }
    return UserSession(
        phone: phone, name: 'Aïssatou Bah', role: Role.client, token: 'demo');
  }

  /// Envoie une action de la file hors ligne.
  /// Retourne null si acceptée, sinon le motif de refus définitif.
  /// Lève une exception en cas de problème réseau (l'action sera retentée).
  Future<String?> push(PendingAction action) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return null;
    }
    final path = switch (action.type) {
      'sale' => '/vendor/sales',
      'order' => '/orders',
      'cancel' => '/orders/cancel',
      'confirm' => '/orders/confirm',
      'restock' => '/vendor/restocks',
      'hours' => '/vendor/hours',
      'handover' => '/vendor/handover',
      'delivery' => '/driver/deliveries',
      _ => '/sync',
    };
    final r = await http
        .post(_u(path),
            headers: {..._headers, 'Idempotency-Key': action.id},
            body: jsonEncode(action.payload))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode == 409 || r.statusCode == 422) {
      // Refus métier (bouteille bloquée, déjà vendue…) : ne pas retenter.
      try {
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        return (j['message'] as String?) ?? tr('Refusée par le dashboard', 'Rejected by the dashboard');
      } catch (_) {
        return tr('Refusée par le dashboard', 'Rejected by the dashboard');
      }
    }
    if (r.statusCode >= 300) throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    return null;
  }

  /// Points de vente avec leurs horaires et leur statut (RPC `public_sites`, sans connexion).
  /// En démonstration : null.
  Future<List<Map<String, dynamic>>?> fetchSites() async {
    if (isDemo) return null;
    final r = await http.get(_u('/sites'), headers: _headers).timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) return null;
    final j = jsonDecode(r.body);
    return j is List ? j.whereType<Map<String, dynamic>>().toList() : null;
  }

  /// Notifications créées par le back-office pour ce compte (RPC `my_notifications`),
  /// plus récentes que [since]. En démonstration, il n'y a pas de serveur : liste vide.
  Future<List<AppNotification>> fetchNotifications({String? since}) async {
    if (isDemo || token == null) return [];
    final r = await http
        .get(_u('/notifications${since == null ? '' : '?since=${Uri.encodeQueryComponent(since)}'}'),
            headers: _headers)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) throw ApiException(tr('Notifications indisponibles', 'Notifications unavailable'));
    return (jsonDecode(r.body) as List<dynamic>)
        .map((e) => AppNotification.fromServer(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// État des commandes du client connecté (RPC `my_orders`) : statut, bouteille préparée, poids.
  /// Retourne null en démonstration.
  Future<List<Map<String, dynamic>>?> fetchMyOrders() async {
    if (isDemo || token == null) return null;
    final r = await http.get(_u('/orders'), headers: _headers).timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) throw ApiException(tr('Commandes indisponibles', 'Orders unavailable'));
    return (jsonDecode(r.body) as List<dynamic>)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  /// Commandes des clients rattachées au site du vendeur (RPC `vendor_orders`).
  /// Retourne null en démonstration : la liste locale reste la référence.
  Future<List<SiteOrder>?> fetchSiteOrders() async {
    if (isDemo || token == null) return null;
    final r = await http.get(_u('/vendor/orders'), headers: _headers).timeout(const Duration(seconds: 15));
    if (r.statusCode >= 300) throw ApiException(tr('Commandes indisponibles', 'Orders unavailable'));
    return (jsonDecode(r.body) as List<dynamic>)
        .map((e) => SiteOrder.fromServer(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  /// Marque des notifications du serveur comme lues (`srv-<id>`).
  Future<void> markNotificationsRead(List<String> ids) async {
    if (isDemo || token == null || ids.isEmpty) return;
    final numeric = ids.where((i) => i.startsWith('srv-')).map((i) => i.substring(4)).toList();
    if (numeric.isEmpty) return;
    await http
        .post(_u('/notifications/read'), headers: _headers, body: jsonEncode({'ids': numeric}))
        .timeout(const Duration(seconds: 15));
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}
