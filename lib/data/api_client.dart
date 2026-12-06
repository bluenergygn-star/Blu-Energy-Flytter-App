import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'models.dart';

/// Accès au back-office Supabase (même base que le dashboard).
///
/// Sans configuration, l'application tourne en mode démonstration
/// (réponses simulées). Pour brancher le projet Supabase :
///   flutter run --dart-define-from-file=env.json
/// avec env.json = {"SUPABASE_URL": "...", "SUPABASE_KEY": "..."}
class ApiClient {
  ApiClient({String? url, String? key})
      : url = url ?? const String.fromEnvironment('SUPABASE_URL'),
        key = key ?? const String.fromEnvironment('SUPABASE_KEY');

  final String url;
  final String key;

  String? token;
  String? refreshToken;

  /// Appelé quand les jetons sont renouvelés (pour les enregistrer).
  void Function(String access, String refresh)? onTokens;

  bool get isDemo => url.isEmpty || key.isEmpty;

  // La clé publique va dans « apikey » ; « Authorization » ne porte que le
  // jeton de l'utilisateur connecté (sinon la requête est anonyme).
  Map<String, String> _headers({bool auth = true}) => {
        'Content-Type': 'application/json',
        'apikey': key,
        if (auth && token != null) 'Authorization': 'Bearer $token',
      };

  Uri _u(String path) => Uri.parse('$url$path');

  static String e164(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    return d.length == 9 ? '+224$d' : '+$d';
  }

  // Connexion par SMS -------------------------------------------------

  Future<void> requestOtp(String phone) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return;
    }
    final r = await http
        .post(_u('/auth/v1/otp'),
            headers: _headers(auth: false),
            body: jsonEncode({'phone': e164(phone), 'create_user': true}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiException(_message(r, 'Envoi du code impossible'));
  }

  /// Vérifie le code. C'est le serveur qui décide du rôle du compte.
  Future<UserSession> verifyOtp(String phone, String code) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (code.length < 4) throw ApiException('Code incorrect');
      return _demoAccount(phone);
    }
    final r = await http
        .post(_u('/auth/v1/verify'),
            headers: _headers(auth: false),
            body: jsonEncode({'type': 'sms', 'phone': e164(phone), 'token': code}))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiException('Code incorrect ou expiré');
    final j = jsonDecode(r.body) as Map<String, dynamic>;
    token = j['access_token'] as String?;
    refreshToken = j['refresh_token'] as String?;

    final ws = await workspace();
    final p = (ws?['profile'] as Map?)?.cast<String, dynamic>();
    if (p == null) throw ApiException('Compte introuvable');
    final role = switch (p['role']) {
      'vendeur' => Role.vendor,
      'livreur' => Role.driver,
      'client' => Role.client,
      _ => throw ApiException('Compte du personnel : utilisez le dashboard web.'),
    };
    final site = (ws?['site'] as Map?)?.cast<String, dynamic>();
    return UserSession(
      phone: phone,
      name: (p['full_name'] as String?) ?? 'Client',
      role: role,
      token: token!,
      refreshToken: refreshToken,
      siteId: site?['code'] as String?,
    );
  }

  Future<bool> _refresh() async {
    if (refreshToken == null) return false;
    try {
      final r = await http
          .post(_u('/auth/v1/token?grant_type=refresh_token'),
              headers: _headers(auth: false), body: jsonEncode({'refresh_token': refreshToken}))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode >= 300) return false;
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      token = j['access_token'] as String?;
      refreshToken = j['refresh_token'] as String?;
      if (token != null && refreshToken != null) onTokens?.call(token!, refreshToken!);
      return token != null;
    } catch (_) {
      return false;
    }
  }

  /// Appel d'une fonction de la base (RPC), avec renouvellement du jeton si besoin.
  Future<http.Response> _rpc(String fn, Map<String, dynamic> args) async {
    Future<http.Response> call() => http
        .post(_u('/rest/v1/rpc/$fn'), headers: _headers(), body: jsonEncode(args))
        .timeout(const Duration(seconds: 25));
    var r = await call();
    if (r.statusCode == 401 && await _refresh()) r = await call();
    return r;
  }

  /// Données de travail selon le rôle (stock, matériel, courses, commandes…).
  Future<Map<String, dynamic>?> workspace() async {
    if (isDemo) return null;
    final r = await _rpc('my_workspace', {});
    if (r.statusCode >= 300) throw ApiException(_message(r, 'Chargement impossible'));
    final d = jsonDecode(r.body);
    return d is Map ? d.cast<String, dynamic>() : null;
  }

  /// Dépôts et stock (lecture publique).
  Future<List<Map<String, dynamic>>> sites() async {
    if (isDemo) return [];
    final r = await http
        .get(_u('/rest/v1/v_sites?select=*&order=name'), headers: _headers(auth: false))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode >= 300) throw ApiException(_message(r, 'Dépôts indisponibles'));
    return (jsonDecode(r.body) as List).map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  /// État du téléphone pour le dashboard (en ligne, envois en attente).
  Future<void> heartbeat({required bool online, required int pending}) async {
    if (isDemo || token == null) return;
    try {
      await _rpc('device_heartbeat', {
        'p_online': online,
        'p_pending': pending,
        'p_app_version': '1.0.0',
        'p_device': null,
      });
    } catch (_) {}
  }

  /// Envoie une action de la file hors ligne.
  /// Retourne null si acceptée, sinon le motif de refus définitif.
  /// Lève une exception en cas de problème réseau (l'action sera retentée).
  Future<String?> push(PendingAction action) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return null;
    }
    final r = await _rpc('app_sync', {'p_type': action.type, 'p_id': action.id, 'p': action.payload});
    if (r.statusCode >= 500 || r.statusCode == 401) throw ApiException('Serveur indisponible');
    if (r.statusCode >= 300) return _message(r, 'Refusée par le dashboard');
    final d = jsonDecode(r.body);
    if (d is Map && d['ok'] == false) return (d['message'] as String?) ?? 'Refusée par le dashboard';
    return null;
  }

  String _message(http.Response r, String fallback) {
    try {
      final j = jsonDecode(r.body);
      if (j is Map) {
        return (j['msg'] ?? j['message'] ?? j['error_description'] ?? fallback).toString();
      }
    } catch (_) {}
    return fallback;
  }

  /// Comptes de démonstration :
  ///  - numéro commençant par 66 → livreur (Mamadou Diallo)
  ///  - numéro commençant par 65 → vendeur (Saran Keïta, Relais Taouyah)
  ///  - autre numéro → client (Aïssatou Bah)
  UserSession _demoAccount(String phone) {
    final p = phone.replaceAll(' ', '');
    if (p.startsWith('66')) {
      return UserSession(phone: phone, name: 'Mamadou Diallo', role: Role.driver, token: 'demo');
    }
    if (p.startsWith('65')) {
      return UserSession(
          phone: phone, name: 'Saran Keïta', role: Role.vendor, token: 'demo', siteId: 'taouyah');
    }
    return UserSession(phone: phone, name: 'Aïssatou Bah', role: Role.client, token: 'demo');
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Distance à vol d'oiseau (km) entre deux points GPS.
double distanceKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  double rad(double d) => d * pi / 180;
  final dLat = rad(lat2 - lat1);
  final dLng = rad(lng2 - lng1);
  final a = sin(dLat / 2) * sin(dLat / 2) + cos(rad(lat1)) * cos(rad(lat2)) * sin(dLng / 2) * sin(dLng / 2);
  return r * 2 * atan2(sqrt(a), sqrt(1 - a));
}
