import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_messaging/firebase_messaging.dart';

import '../config/firebase_app.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await initializeFirebase();
  developer.log('Handling background FCM message: ${message.messageId}', name: 'push');
}

/// What the system says about notifications for this app. [unavailable] is
/// a build or test without Firebase.
enum PushPermission { unavailable, notDetermined, granted, denied }

/// Manages FCM push notification permissions, tokens, and handlers.
///
/// It never asks for permission on its own: the system prompt is shown once
/// per install, so it waits for [requestPermission] at a moment the player
/// can see why (`maybeAskForPush`, or the Settings switch).
class PushNotificationService {
  PushNotificationService({this.available = true});

  final bool available;

  // Read on use: touching it without Firebase set up throws.
  FirebaseMessaging get _messaging => FirebaseMessaging.instance;
  final _tokens = StreamController<String?>.broadcast();
  String? _fcmToken;
  StreamSubscription<String>? _refresh;

  String? get fcmToken => _fcmToken;

  /// The device token as it becomes known or changes.
  Stream<String?> get tokenChanges => _tokens.stream;

  Future<void> initialize({
    void Function(RemoteMessage message)? onForegroundMessage,
    void Function(RemoteMessage message)? onNotificationOpened,
  }) async {
    if (!available) return;
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    if (await permission() == PushPermission.granted) await _loadToken();

    FirebaseMessaging.onMessage.listen((message) {
      developer.log('Foreground notification: ${message.notification?.title}', name: 'push');
      onForegroundMessage?.call(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      developer.log('App opened from notification: ${message.notification?.title}', name: 'push');
      onNotificationOpened?.call(message);
    });

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      developer.log('Initial notification: ${initialMessage.notification?.title}', name: 'push');
      onNotificationOpened?.call(initialMessage);
    }
  }

  Future<PushPermission> permission() async {
    if (!available) return PushPermission.unavailable;
    try {
      final settings = await _messaging.getNotificationSettings();
      return _permissionOf(settings.authorizationStatus);
    } catch (e) {
      developer.log('Failed to read notification settings: $e', name: 'push');
      return PushPermission.unavailable;
    }
  }

  /// Shows the system prompt if it was never answered; once denied, only the
  /// system Settings app can turn notifications on.
  Future<PushPermission> requestPermission() async {
    if (!available) return PushPermission.unavailable;
    try {
      final settings = await _messaging.requestPermission();
      final result = _permissionOf(settings.authorizationStatus);
      if (result == PushPermission.granted) await _loadToken();
      return result;
    } catch (e) {
      developer.log('Failed to ask for notifications: $e', name: 'push');
      return PushPermission.unavailable;
    }
  }

  PushPermission _permissionOf(AuthorizationStatus status) => switch (status) {
    AuthorizationStatus.authorized || AuthorizationStatus.provisional => PushPermission.granted,
    AuthorizationStatus.denied || AuthorizationStatus.deniedPermanently => PushPermission.denied,
    AuthorizationStatus.notDetermined => PushPermission.notDetermined,
  };

  // The server sends to FCM registration tokens; the installation ids of
  // register()/onRegistered need its direct-send API, which it doesn't use.
  Future<void> _loadToken() async {
    try {
      // ignore: deprecated_member_use
      _fcmToken = await _messaging.getToken();
      _tokens.add(_fcmToken);
    } catch (e) {
      developer.log('Failed to get FCM token: $e', name: 'push');
    }
    // ignore: deprecated_member_use
    _refresh ??= _messaging.onTokenRefresh.listen((newToken) {
      _fcmToken = newToken;
      _tokens.add(newToken);
    });
  }

  Future<void> dispose() async {
    await _refresh?.cancel();
    await _tokens.close();
  }
}
