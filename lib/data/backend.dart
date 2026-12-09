import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Le serveur vu par l'application : connexion par SMS et appel des fonctions de la base.
/// L'interface permet aux tests de remplacer Supabase.
abstract class Backend {
  /// Une session Supabase valide est présente sur le téléphone.
  bool get signedIn;

  /// [phone] au format international (+224…).
  Future<void> sendOtp(String phone);
  Future<void> verifyOtp(String phone, String code);
  Future<void> signOut();

  /// Appelle une fonction de la base. Lève [BackendRefusal] pour un refus définitif,
  /// toute autre exception signifie « réessayer plus tard ».
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]);

  /// Lignes de [table] dont [column] correspond au motif [like] (droits RLS appliqués).
  Future<List<Map<String, dynamic>>> find(String table, String columns,
      {required String column, required String like});

  /// Ajoute une ligne. Mêmes exceptions que [rpc].
  Future<void> insert(String table, Map<String, dynamic> row);

  /// Appelle une fonction Edge (ex. `create_payment`). Lève [BackendRefusal] si le serveur refuse.
  Future<Map<String, dynamic>> invoke(String fn, Map<String, dynamic> body);
}

/// Refus définitif du serveur (droits, donnée invalide) : inutile de renvoyer.
class BackendRefusal implements Exception {
  BackendRefusal(this.message);
  final String message;
  @override
  String toString() => message;
}

class SupabaseBackend implements Backend {
  SupabaseBackend._(this._client);

  final SupabaseClient _client;

  /// Valeurs lues à la compilation : `flutter run --dart-define-from-file=env.json`.
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const key = String.fromEnvironment('SUPABASE_KEY');

  /// Null sans configuration : l'application tourne alors en démonstration.
  static Future<SupabaseBackend?> fromEnvironment() async {
    if (url.isEmpty || key.isEmpty) return null;
    final supabase = await Supabase.initialize(
      url: url,
      publishableKey: key,
      authOptions: const FlutterAuthClientOptions(localStorage: SecureSessionStorage()),
    );
    return SupabaseBackend._(supabase.client);
  }

  @override
  bool get signedIn => _client.auth.currentSession != null;

  @override
  Future<void> sendOtp(String phone) => _client.auth.signInWithOtp(phone: phone);

  @override
  Future<void> verifyOtp(String phone, String code) =>
      _client.auth.verifyOTP(phone: phone, token: code, type: OtpType.sms);

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) =>
      _guard(() async => await _client.rpc(fn, params: params));

  @override
  Future<List<Map<String, dynamic>>> find(String table, String columns,
          {required String column, required String like}) =>
      _guard(() async => await _client.from(table).select(columns).like(column, like));

  @override
  Future<void> insert(String table, Map<String, dynamic> row) =>
      _guard(() async => await _client.from(table).insert(row));

  @override
  Future<Map<String, dynamic>> invoke(String fn, Map<String, dynamic> body) async {
    try {
      final res = await _client.functions.invoke(fn, body: body).timeout(const Duration(seconds: 30));
      return Map<String, dynamic>.from(res.data as Map);
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map && d['message'] is String ? d['message'] as String : 'Erreur ${e.status}';
      // 4xx : refus définitif ; 5xx : réessayer plus tard.
      if (e.status >= 400 && e.status < 500) throw BackendRefusal(msg);
      throw Exception(msg);
    }
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call().timeout(const Duration(seconds: 20));
    } on PostgrestException catch (e) {
      final code = e.code ?? '';
      // 22 : donnée invalide, 23 : contrainte, P0001 : règle métier, 42501 : droits.
      // Sans session, un 42501 vient seulement de la connexion perdue : on réessaiera.
      if (code.startsWith('22') || code.startsWith('23') || code == 'P0001' || (code == '42501' && signedIn)) {
        throw BackendRefusal(e.message);
      }
      rethrow;
    }
  }
}

/// Le jeton de connexion est gardé dans le coffre du téléphone (Keystore / Keychain),
/// jamais en clair dans les préférences.
class SecureSessionStorage extends LocalStorage {
  const SecureSessionStorage();

  static const _storage = FlutterSecureStorage();
  static const _key = 'supabase_session';

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() => _storage.containsKey(key: _key);

  @override
  Future<String?> accessToken() => _storage.read(key: _key);

  @override
  Future<void> removePersistedSession() => _storage.delete(key: _key);

  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(key: _key, value: persistSessionString);
}
