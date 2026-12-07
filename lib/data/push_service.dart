import '../core/i18n.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'models.dart';

/// Notifications du système (barre d'état du téléphone).
///
/// Utilisées quand l'application n'est pas au premier plan ; au premier plan,
/// c'est la bannière intégrée à l'application qui s'affiche.
/// Tant que [init] n'a pas réussi (tests, plateforme non gérée), tout est sans effet :
/// une notification ne doit jamais faire échouer le travail du terrain.
class PushService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  /// Appelé quand l'utilisateur touche une notification du système.
  VoidCallback? onOpen;

  static AndroidNotificationDetails get _channel => AndroidNotificationDetails(
    'blue_energy_events',
    tr('Activité blue energy', 'blue energy activity'),
    channelDescription: tr('Commandes, livraisons, stock et réassorts', 'Orders, deliveries, stock and restocks'),
    importance: Importance.high,
    priority: Priority.high,
  );

  Future<void> init() async {
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          // La permission est demandée plus tard, au moment de la connexion.
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
        onDidReceiveNotificationResponse: (_) => onOpen?.call(),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications système indisponibles : $e');
    }
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13+, iOS).
  Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('Autorisation de notification refusée : $e');
    }
  }

  Future<void> show(AppNotification n) async {
    if (!_ready) return;
    try {
      await _plugin.show(
        id: n.id.hashCode & 0x7fffffff,
        title: n.title,
        body: n.body,
        notificationDetails: NotificationDetails(
          android: _channel,
          iOS: const DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      debugPrint('Notification non affichée : $e');
    }
  }
}
