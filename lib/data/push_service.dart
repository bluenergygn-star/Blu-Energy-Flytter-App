import 'dart:async';

import '../core/i18n.dart';
import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'models.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

/// Notifications du système (barre d'état du téléphone).
///
/// Utilisées quand l'application n'est pas au premier plan ; au premier plan,
/// c'est la bannière intégrée à l'application qui s'affiche.
/// Tant que [init] n'a pas réussi (tests, plateforme non gérée), tout est sans effet :
/// une notification ne doit jamais faire échouer le travail du terrain.
class PushService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  FirebaseMessaging? _messaging;
  StreamSubscription<RemoteMessage>? _messageSubscription;
  StreamSubscription<RemoteMessage>? _openSubscription;
  StreamSubscription<String>? _registeredSubscription;
  StreamSubscription<String>? _unregisteredSubscription;
  bool _firebaseReady = false;
  bool _pendingOpen = false;
  String? _installationId;
  VoidCallback? _onOpen;

  /// Appelé quand l'utilisateur touche une notification du système.
  set onOpen(VoidCallback? callback) {
    _onOpen = callback;
    if (callback != null && _pendingOpen) {
      _pendingOpen = false;
      scheduleMicrotask(callback);
    }
  }

  /// Notification FCM reçue au premier plan, intégrée au centre existant.
  ValueChanged<AppNotification>? onMessage;

  /// Enregistre le Firebase Installation ID (FID) après connexion.
  Future<void> Function(String installationId)? onRegistered;

  String get platform => defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
  String? get installationId => _installationId;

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
        onDidReceiveNotificationResponse: (_) => _dispatchOpen(),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notifications système indisponibles : $e');
    }

    if (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS) return;
    try {
      await Firebase.initializeApp();
      _messaging = FirebaseMessaging.instance;
      FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
      _messageSubscription = FirebaseMessaging.onMessage.listen(_receiveRemoteMessage);
      _openSubscription = FirebaseMessaging.onMessageOpenedApp.listen((message) {
        _receiveRemoteMessage(message);
        _dispatchOpen();
      });
      _registeredSubscription = _messaging!.onRegistered.listen((installationId) {
        _installationId = installationId;
        final callback = onRegistered;
        if (callback != null) unawaited(callback(installationId));
      });
      _unregisteredSubscription = _messaging!.onUnregistered.listen((installationId) {
        if (_installationId == installationId) _installationId = null;
      });
      final initialMessage = await _messaging!.getInitialMessage();
      if (initialMessage != null) {
        _receiveRemoteMessage(initialMessage);
        _dispatchOpen();
      }
      _firebaseReady = true;
    } catch (e) {
      debugPrint('Firebase Messaging indisponible : $e');
    }
  }

  /// Demande l'autorisation d'afficher des notifications (Android 13+, iOS).
  Future<void> requestPermission() async {
    if (_firebaseReady) {
      try {
        await _messaging?.requestPermission(alert: true, badge: true, sound: true);
      } catch (e) {
        debugPrint('Autorisation FCM refusée : $e');
      }
    }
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

  Future<void> register() async {
    if (!_firebaseReady) return;
    await _messaging?.register();
  }

  Future<void> unregister() async {
    if (!_firebaseReady) return;
    await _messaging?.unregister();
  }

  Future<void> dispose() async {
    await _messageSubscription?.cancel();
    await _openSubscription?.cancel();
    await _registeredSubscription?.cancel();
    await _unregisteredSubscription?.cancel();
  }

  void _receiveRemoteMessage(RemoteMessage message) {
    final data = message.data;
    final rawId = data['notification_id'] ?? data['id'];
    final kindName = data['kind'];
    final kind = NotifKind.values.firstWhere(
      (value) => value.name == kindName,
      orElse: () => NotifKind.info,
    );
    final rawDate = data['created_at'] ?? data['at'];
    final at = rawDate == null ? null : DateTime.tryParse(rawDate)?.toLocal();
    final title = message.notification?.title ?? data['title'] ?? tr('Nouvelle notification', 'New notification');
    final body = message.notification?.body ?? data['body'] ?? '';
    onMessage?.call(AppNotification(
      id: rawId == null ? 'fcm-${message.messageId ?? DateTime.now().microsecondsSinceEpoch}' : 'srv-$rawId',
      kind: kind,
      title: title,
      body: body,
      at: at ?? DateTime.now(),
      ref: data['ref'],
    ));
  }

  void _dispatchOpen() {
    final callback = _onOpen;
    if (callback == null) {
      _pendingOpen = true;
    } else {
      callback();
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
