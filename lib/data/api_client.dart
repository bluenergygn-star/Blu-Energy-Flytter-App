import '../core/i18n.dart';
import 'dart:async';
import 'dart:convert';

import 'backend.dart';
import 'models.dart';

/// Accès à la base unique (même base que le dashboard).
///
/// Sans serveur configuré, l'application tourne en mode démonstration :
/// les réponses sont simulées localement.
/// Pour brancher le vrai serveur :
///   flutter run --dart-define-from-file=env.json
class ApiClient {
  ApiClient({this.backend});

  final Backend? backend;

  bool get isDemo => backend == null || reviewing;

  /// Accès des examinateurs de Google Play, qui ne peuvent pas recevoir le code par email :
  /// ces adresses ouvrent la démonstration, sans jamais toucher au serveur.
  static const reviewCode = '270914';
  static const _reviewAccounts = {
    'client@review.blue-energy.gn': 'aissatou@demo.blue-energy.gn',
    'driver@review.blue-energy.gn': 'mamadou@demo.blue-energy.gn',
    'seller@review.blue-energy.gn': 'saran@demo.blue-energy.gn',
  };

  /// Vrai tant qu'un compte examinateur est ouvert.
  bool reviewing = false;

  bool _isReview(String email) =>
      backend != null && _reviewAccounts.containsKey(email.trim().toLowerCase());

  /// Espaces que le compte connecté peut ouvrir. Plus d'un seulement pour un livreur ou
  /// un vendeur confirmé par l'administrateur (le sien, ou client).
  List<Role> roleChoices = const [];

  /// Livraisons encore attribuées au livreur à l'ouverture de sa session.
  int openDeliveries = 0;

  /// La dernière demande livreur / vendeur de ce nouveau compte a été refusée.
  bool requestRejected = false;

  static String _serverRole(Role r) => switch (r) {
        Role.client => 'client',
        Role.driver => 'livreur',
        Role.vendor => 'vendeur',
      };

  /// Demande « je suis livreur / vendeur » : aucun accès avant confirmation par
  /// l'administrateur, la connexion ouverte par le code est donc refermée.
  Future<void> requestStaffRole(String fullName, String phone, Role role) async {
    final Object? r;
    try {
      r = await backend!.rpc('request_staff_role', {
        'p_full_name': fullName,
        'p_phone': phone,
        'p_role': _serverRole(role),
      });
    } on BackendRefusal catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
    if (r is! Map || r['ok'] != true) {
      throw SignUpRefused(
          r is Map ? r['code'] as String? : null,
          (r is Map ? r['message'] as String? : null) ??
              tr('Inscription impossible', 'Could not sign up'));
    }
    await signOut();
  }

  /// Change l'espace du compte (RPC `choose_role`, qui revérifie le droit).
  Future<UserSession> chooseRole(Role role) async {
    final Object? r;
    try {
      r = await backend!.rpc('choose_role', {'p_role': _serverRole(role)});
    } catch (_) {
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
    if (r is! Map || r['ok'] != true) {
      throw ApiException((r is Map ? r['message'] as String? : null) ??
          tr('Serveur indisponible', 'Server unavailable'));
    }
    return _session();
  }

  /// État de la dernière demande livreur / vendeur : `pending`, `rejected`… ou null.
  Future<String?> _requestStatus() async {
    try {
      final r = await backend!.rpc('my_role_request');
      return r is Map ? r['status'] as String? : null;
    } catch (_) {
      return null; // base pas encore à jour : inscription normale
    }
  }

  /// Longueur du code email : Supabase envoie 6 chiffres.
  int get codeLength => backend == null ? 4 : 6;

  /// Une connexion enregistrée sur le téléphone est-elle encore valable ?
  bool get signedIn => backend?.signedIn ?? true;

  /// Envoie le code email de connexion.
  Future<void> requestOtp(String email) async {
    if (isDemo || _isReview(email)) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return;
    }
    try {
      await backend!.sendOtp(email.trim().toLowerCase());
    } catch (_) {
      throw ApiException(
          tr('Envoi du code impossible', 'Could not send the code'));
    }
  }

  /// Vérifie le code. C'est le serveur qui décide du rôle du compte.
  Future<UserSession> verifyOtp(String email, String code) async {
    roleChoices = const [];
    openDeliveries = 0;
    requestRejected = false;
    if (_isReview(email)) {
      if (code != reviewCode) throw ApiException(tr('Code incorrect', 'Wrong code'));
      reviewing = true;
      final a = _demoAccount(_reviewAccounts[email.trim().toLowerCase()]!);
      return UserSession(
          phone: a.phone, name: a.name, role: a.role, token: 'review', siteId: a.siteId);
    }
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      if (code.length != codeLength)
        throw ApiException(tr('Code incorrect', 'Wrong code'));
      return _demoAccount(email);
    }
    try {
      await backend!.verifyOtp(email.trim().toLowerCase(), code);
    } catch (_) {
      throw ApiException(tr('Code incorrect', 'Wrong code'));
    }
    try {
      return await _session();
    } on ProfileNeeded {
      final status = await _requestStatus();
      if (status == 'pending') {
        await signOut();
        throw ApiException(tr(
            'Votre demande attend la confirmation de blue energy.',
            'Your request is waiting for blue energy to confirm it.'));
      }
      // Nouveau compte : la connexion reste ouverte le temps de créer son profil.
      requestRejected = status == 'rejected';
      rethrow;
    } catch (e) {
      // Compte refusé ou profil illisible : on ne garde pas de connexion à moitié ouverte.
      await signOut();
      if (e is ApiException) rethrow;
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
  }

  Future<UserSession> _session() async {
    final ws = await fetchWorkspace();
    if (ws == null) throw ProfileNeeded();
    final profile = ws['profile'] as Map?;
    // Un numéro = une seule catégorie, décidée par le serveur. Le personnel du dashboard
    // (admin, dispatch…) n'a pas d'espace dans l'application.
    final role = roleFromServer(profile?['role']);
    if (role == null) {
      throw ApiException(tr(
          'Cette adresse n\'a pas d\'espace dans l\'application. '
              'Contactez blue energy.',
          'This email has no space in the app. Contact blue energy.'));
    }
    final siteCode = (ws['site'] as Map?)?['code'] as String?;
    if (role == Role.vendor && siteCode == null) {
      throw ApiException(tr(
          'Ce compte vendeur n\'est rattaché à aucun point de vente. '
              'Contactez blue energy.',
          'This seller account is not attached to any point of sale. Contact blue energy.'));
    }
    final phone = (profile?['phone'] as String?)?.replaceAll(RegExp(r'[^0-9]'), '');
    if (phone == null || phone.length < 9) {
      throw ApiException(tr(
          'Ce compte doit avoir un numéro de téléphone dans son profil. Contactez blue energy.',
          'This account needs a phone number in its profile. Contact blue energy.'));
    }
    final field = roleFromServer(profile?['field_role']);
    roleChoices = field == null || field == Role.client
        ? const []
        : [Role.client, field];
    openDeliveries =
        role == Role.driver ? (ws['courses'] as List?)?.length ?? 0 : 0;
    return UserSession(
      phone: phone.length == 12 && phone.startsWith('224') ? phone.substring(3) : phone,
      name: (profile?['full_name'] as String?) ?? role.label,
      role: role,
      // Le vrai jeton reste dans le coffre sécurisé géré par Supabase.
      token: 'supabase',
      siteId: siteCode,
    );
  }

  /// Premier passage d'un client (RPC `create_client_profile`). Le téléphone n'est qu'un
  /// contact pour le livreur : il ne sert jamais à se connecter.
  Future<UserSession> createClientProfile(String fullName, String phone) async {
    final Object? r;
    try {
      r = await backend!.rpc('create_client_profile',
          {'p_full_name': fullName, 'p_phone': phone});
    } on BackendRefusal catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
    if (r is! Map || r['ok'] != true) {
      throw SignUpRefused(
          r is Map ? r['code'] as String? : null,
          (r is Map ? r['message'] as String? : null) ??
              tr('Inscription impossible', 'Could not sign up'));
    }
    try {
      return await _session();
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
  }

  /// Note une livraison (RPC `rate_order`) ; un nouvel envoi remplace la note.
  Future<void> rateOrder(String ref, int stars, String comment) async {
    if (isDemo) return;
    final Object? r;
    try {
      r = await backend!.rpc('rate_order', {
        'p_ref': ref,
        'p_rating': stars,
        'p_comment': comment.isEmpty ? null : comment,
      });
    } on BackendRefusal catch (e) {
      throw ApiException(e.message);
    } catch (_) {
      throw ApiException(tr('Serveur indisponible', 'Server unavailable'));
    }
    if (r is! Map || r['ok'] != true) {
      throw ApiException((r is Map ? r['message'] as String? : null) ??
          tr('Note non enregistrée', 'Rating not saved'));
    }
  }

  Future<void> signOut() async {
    try {
      await backend?.signOut();
    } catch (_) {
      // hors réseau : la session locale est tout de même effacée
    }
  }

  /// Lie un Firebase Installation ID au compte connecté. RPC fourni par le dashboard.
  Future<void> registerPushDevice(
      String installationId, String platform) async {
    if (isDemo) return;
    // Le serveur (push_devices.token) nomme ce paramètre p_token.
    await backend!.rpc('register_push_device',
        {'p_token': installationId, 'p_platform': platform});
  }

  /// Retire l'installation Firebase du compte avant la déconnexion.
  Future<void> unregisterPushDevice(String installationId) async {
    if (isDemo) return;
    await backend!
        .rpc('unregister_push_device', {'p_token': installationId});
  }

  /// Updates the authenticated client's name in the profile and customer record.
  Future<void> updateClientProfileName(String fullName) async {
    if (isDemo) return;
    await backend!
        .rpc('update_client_profile_name', {'p_full_name': fullName.trim()});
  }

  /// Comptes de démonstration sélectionnés par leur adresse email.
  UserSession _demoAccount(String email) {
    final e = email.trim().toLowerCase();
    if (e == 'mamadou@demo.blue-energy.gn') {
      return UserSession(
          phone: '661170000',
          name: 'Mamadou Diallo',
          role: Role.driver,
          token: 'demo');
    }
    if (e == 'saran@demo.blue-energy.gn') {
      return UserSession(
          phone: '651230000',
          name: 'Saran Keïta',
          role: Role.vendor,
          token: 'demo',
          siteId: 'taouyah');
    }
    return UserSession(
        phone: '622450000', name: 'Aïssatou Bah', role: Role.client, token: 'demo');
  }

  /// Envoie une action de la file hors ligne.
  /// Retourne null si acceptée, sinon le motif de refus définitif.
  /// Lève une exception en cas de problème réseau (l'action sera retentée).
  Future<String?> push(PendingAction action) async {
    if (isDemo) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      return null;
    }
    final server = backend!;
    if (!server.signedIn)
      throw ApiException(tr('Reconnectez-vous', 'Sign in again'));
    final p = action.payload;
    final dynamic result;
    try {
      result = await switch (action.type) {
        'cancel' => server.rpc('cancel_order', {'p_ref': p['ref']}),
        'complaint' => _sendComplaint(server, action),
        'confirm' => server.rpc(
            'confirm_delivery', {'p_ref': p['ref'], 'p_bottle': p['bottle']}),
        _ => server.rpc('app_sync',
            {'p_type': action.type, 'p_id': action.id, 'p': _utcDates(p)}),
      };
    } on BackendRefusal catch (e) {
      return e.message;
    }
    if (result is Map && result['ok'] == false) {
      return (result['message'] as String?) ??
          tr('Refusée par le dashboard', 'Rejected by the dashboard');
    }
    if (result is Map) action.serverRef = result['ref'] as String?;
    if (action.type == 'order' && p['lat'] != null && p['lng'] != null) {
      try {
        await server.rpc('set_order_location',
            {'p_client_ref': action.id, 'p_lat': p['lat'], 'p_lng': p['lng']});
      } on BackendRefusal {
        // La commande est enregistrée ; seul le point GPS est refusé.
      } catch (e) {
        // Fonction pas encore installée sur le serveur : la commande ne doit pas rester bloquée.
        if (!'$e'.contains('PGRST202')) rethrow;
      }
    }
    return null;
  }

  /// Signalement d'un client : ajouté à la table `complaints` (droit d'écriture du client).
  /// L'identifiant en tête de description évite un doublon si l'envoi est répété.
  static Future<Map<String, dynamic>?> _sendComplaint(
      Backend server, PendingAction a) async {
    final customer = await server.rpc('current_customer_id');
    if (customer == null) {
      return {
        'ok': false,
        'message': tr('Compte client introuvable', 'Customer account not found')
      };
    }
    final tag = '[${a.id}]';
    final already = await server.find('complaints', 'id',
        column: 'description', like: '$tag%');
    if (already.isNotEmpty) return null;
    String? photo;
    final image = a.payload['photo'] as String?;
    if (image != null) {
      try {
        photo = await server.upload('complaint-photos', '${a.id}.jpg', base64Decode(image));
      } on BackendRefusal {
        a.payload['photoSkipped'] = true;
      } catch (_) {
        // Une fuite de gaz n'attend pas sa photo.
        if (a.payload['type'] != 'fuite') rethrow;
        a.payload['photoSkipped'] = true;
      }
    }
    final ref = a.payload['ref'] as String?;
    final order = ref == null
        ? const <Map<String, dynamic>>[]
        : await server.find('orders', 'id', column: 'ref', like: ref);
    await server.insert('complaints', {
      'customer_id': customer,
      'type': a.payload['type'],
      'description':
          '$tag ${a.payload['description']}${ref == null ? '' : ' (commande $ref)'}',
      if (order.isNotEmpty) 'order_id': order.first['id'],
      if (photo != null) 'photo_url': photo,
      'created_at': a.createdAt.toUtc().toIso8601String(),
    });
    return null;
  }

  /// Les heures sont enregistrées en heure locale sans fuseau : le serveur les lirait en UTC.
  static Map<String, dynamic> _utcDates(Map<String, dynamic> p) => {
        ...p,
        for (final k in const ['at', 'createdAt', 'scannedAt'])
          if (p[k] is String)
            k: DateTime.parse(p[k] as String).toUtc().toIso8601String(),
      };

  static List<Map<String, dynamic>> _rows(dynamic data) =>
      (data as List<dynamic>)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  /// Données de travail selon le rôle (RPC `my_workspace`). Null en démonstration.
  Future<Map<String, dynamic>?> fetchWorkspace() async {
    if (isDemo) return null;
    final data = await backend!.rpc('my_workspace');
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  /// Points GPS des courses du livreur. Null si le serveur ne les fournit pas (encore).
  Future<List<Map<String, dynamic>>?> fetchOrderLocations() => _optional('driver_order_locations');

  /// Prix du matériel. Null en démonstration ou si le serveur ne les fournit pas (encore).
  Future<List<Map<String, dynamic>>?> fetchEquipmentPrices() => _optional('catalog_prices');

  Future<List<Map<String, dynamic>>?> _optional(String fn) async {
    if (isDemo) return null;
    try {
      final data = await backend!.rpc(fn);
      return data is List ? _rows(data) : null;
    } catch (_) {
      return null;
    }
  }

  /// État du téléphone (en ligne, envois en attente), affiché au dashboard.
  Future<void> heartbeat({required int pending, bool online = true}) async {
    if (isDemo) return;
    await backend!.rpc('device_heartbeat', {'p_online': online, 'p_pending': pending});
  }

  /// Points de vente avec leurs horaires et leur statut (RPC `public_sites`, sans connexion).
  /// En démonstration : null.
  Future<List<Map<String, dynamic>>?> fetchSites() async {
    if (isDemo) return null;
    return _rows(await backend!.rpc('public_sites'));
  }

  /// Notifications créées par le back-office pour ce compte (RPC `my_notifications`),
  /// plus récentes que [since]. En démonstration, il n'y a pas de serveur : liste vide.
  Future<List<AppNotification>> fetchNotifications({String? since}) async {
    if (isDemo) return [];
    return _rows(await backend!.rpc('my_notifications', {'p_since': since}))
        .map(AppNotification.fromServer)
        .toList();
  }

  /// État des commandes du client connecté (RPC `my_orders`) : statut, bouteille préparée, poids.
  /// Retourne null en démonstration.
  Future<List<Map<String, dynamic>>?> fetchMyOrders() async {
    if (isDemo) return null;
    return _rows(await backend!.rpc('my_orders'));
  }

  /// Adresse de la page de paiement Chap Chap Pay pour une commande déjà envoyée au serveur.
  /// Lève [ApiException] avec un message lisible si le paiement est refusé.
  Future<String> createPayment(String clientRef) async {
    try {
      final r =
          await backend!.invoke('create_payment', {'client_ref': clientRef});
      final url = r['url'] as String?;
      if (r['ok'] != true || url == null)
        throw ApiException((r['message'] as String?) ??
            tr('Paiement indisponible', 'Payment unavailable'));
      return url;
    } on BackendRefusal catch (e) {
      throw ApiException(e.message);
    }
  }

  /// Commandes des clients rattachées au site du vendeur (RPC `vendor_orders`).
  /// Retourne null en démonstration : la liste locale reste la référence.
  Future<List<SiteOrder>?> fetchSiteOrders() async {
    if (isDemo) return null;
    return _rows(await backend!.rpc('vendor_orders'))
        .map(SiteOrder.fromServer)
        .toList();
  }

  /// Messages d'une discussion (RPC `chat_messages`) : `support` ou `order:<référence>`.
  /// Null en démonstration : la discussion reste locale.
  Future<List<ChatMessage>?> fetchChat(String thread) async {
    if (isDemo) return null;
    return _rows(await backend!.rpc('chat_messages', {'p_key': thread})).map((m) {
      final at = DateTime.tryParse('${m['created_at']}')?.toLocal();
      return ChatMessage(
        (m['body'] as String?) ?? '',
        mine: m['mine'] == true,
        time: at == null
            ? ''
            : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
        author: m['mine'] == true ? null : m['author'] as String?,
      );
    }).toList();
  }

  /// Envoie un message (RPC `chat_send`). [clientId] évite un doublon si l'envoi est répété.
  /// Lève une exception en cas d'échec : le message n'est pas parti.
  Future<void> sendChat(String thread, String text, String clientId) async {
    if (isDemo) return;
    try {
      await backend!.rpc('chat_send',
          {'p_key': thread, 'p_body': text, 'p_client_id': clientId});
    } on BackendRefusal catch (e) {
      throw ApiException(e.message);
    }
  }

  /// Marque des notifications du serveur comme lues (`srv-<id>`).
  Future<void> markNotificationsRead(List<String> ids) async {
    if (isDemo) return;
    final numeric = ids
        .where((i) => i.startsWith('srv-'))
        .map((i) => int.tryParse(i.substring(4)))
        .whereType<int>()
        .toList();
    if (numeric.isEmpty) return;
    await backend!.rpc('mark_notifications_read', {'p_ids': numeric});
  }
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Code email correct, mais pas encore de profil : l'écran d'inscription s'ouvre.
class ProfileNeeded extends ApiException {
  ProfileNeeded()
      : super(tr('Complétez votre inscription', 'Complete your registration'));
}

/// Refus de `create_client_profile` : [code] dit quoi faire.
class SignUpRefused extends ApiException {
  SignUpRefused(this.code, String message) : super(message);
  final String? code;
}
