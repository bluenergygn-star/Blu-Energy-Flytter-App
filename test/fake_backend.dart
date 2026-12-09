import 'package:blue_energy/data/backend.dart';

/// Faux serveur : note les appels et répond avec les réponses données par fonction.
class FakeBackend implements Backend {
  FakeBackend([this.replies = const {}]);

  final Map<String, dynamic> replies;
  final List<(String, Map<String, dynamic>?)> calls = [];
  final List<String> otpPhones = [];
  final List<(String, Map<String, dynamic>)> inserts = [];

  /// Lignes rendues par [find], par table.
  final Map<String, List<Map<String, dynamic>>> rows = {};

  @override
  bool signedIn = true;

  @override
  Future<void> sendOtp(String phone) async => otpPhones.add(phone);

  @override
  Future<void> verifyOtp(String phone, String code) async => signedIn = true;

  @override
  Future<void> signOut() async => signedIn = false;

  @override
  Future<dynamic> rpc(String fn, [Map<String, dynamic>? params]) async {
    calls.add((fn, params));
    final reply = replies[fn];
    if (reply is Exception) throw reply;
    return reply;
  }

  @override
  Future<List<Map<String, dynamic>>> find(String table, String columns,
          {required String column, required String like}) async =>
      rows[table] ?? [];

  @override
  Future<Map<String, dynamic>> invoke(String fn, Map<String, dynamic> body) async {
    calls.add((fn, body));
    final reply = replies[fn];
    if (reply is Exception) throw reply;
    return Map<String, dynamic>.from((reply as Map?) ?? {'ok': true});
  }

  @override
  Future<void> insert(String table, Map<String, dynamic> row) async {
    final reply = replies['insert'];
    if (reply is Exception) throw reply;
    inserts.add((table, row));
  }
}
