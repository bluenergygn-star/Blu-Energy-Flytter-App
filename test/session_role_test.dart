import 'package:blue_energy/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Un numéro = une seule catégorie, décidée par le serveur : l'application ne
/// remplace jamais une catégorie inconnue par « client ».
void main() {
  Map<String, dynamic> json(Object? role, {String? site}) => {
        'phone': '622450000',
        'name': 'Test',
        'role': role,
        'token': 't',
        if (site != null) 'siteId': site,
      };

  test('les noms français du serveur et les noms de l\'application sont acceptés', () {
    expect(roleFromServer('client'), Role.client);
    expect(roleFromServer('livreur'), Role.driver);
    expect(roleFromServer('driver'), Role.driver);
    expect(roleFromServer('vendeur'), Role.vendor);
    expect(roleFromServer('vendor'), Role.vendor);
  });

  test('le personnel du dashboard et les catégories inconnues n\'ont pas d\'espace', () {
    for (final r in ['admin', 'dispatch', 'agent_appel', 'comptable', '', null, 42]) {
      expect(roleFromServer(r), isNull, reason: '$r');
      expect(() => UserSession.fromJson(json(r)), throwsFormatException, reason: '$r');
    }
  });

  test('une session livreur renvoyée en « livreur » reste livreur', () {
    expect(UserSession.fromJson(json('livreur')).role, Role.driver);
    expect(UserSession.fromJson(json('vendeur', site: 'taouyah')).siteId, 'taouyah');
  });

  test('une session enregistrée garde sa catégorie', () {
    for (final role in Role.values) {
      final s = UserSession(phone: '1', name: 'n', role: role, token: 't');
      expect(UserSession.fromJson(s.toJson()).role, role);
    }
  });
}
