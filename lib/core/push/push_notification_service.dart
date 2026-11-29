import 'dart:async';
import 'dart:developer' as developer;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../../firebase_options.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  developer.log(
    'Handling background FCM message: ${message.messageId}',
    name: 'push',
  );
}

/// Manages FCM push notification permissions, tokens, and handlers.
class PushNotificationService {
  PushNotificationService();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  String? _fcmToken;

  String? get fcmToken => _fcmToken;

  Future<void> initialize({
    void Function(RemoteMessage message)? onForegroundMessage,
    void Function(RemoteMessage message)? onNotificationOpened,
  }) async {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
    );

    developer.log(
      'FCM authorization status: ${settings.authorizationStatus}',
      name: 'push',
    );

    if (settings.authorizationStatus == AuthorizationStatus.authorized ||
        settings.authorizationStatus == AuthorizationStatus.provisional) {
      try {
        _fcmToken = await _messaging.getToken();
        developer.log('FCM Token: $_fcmToken', name: 'push');
      } catch (e) {
        developer.log('Failed to get FCM token: $e', name: 'push');
      }

      _messaging.onTokenRefresh.listen((newToken) {
        _fcmToken = newToken;
        developer.log('FCM Token refreshed: $newToken', name: 'push');
      });
    }

    FirebaseMessaging.onMessage.listen((message) {
      developer.log(
        'Foreground notification: ${message.notification?.title}',
        name: 'push',
      );
      onForegroundMessage?.call(message);
    });

    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      developer.log(
        'App opened from notification: ${message.notification?.title}',
        name: 'push',
      );
      onNotificationOpened?.call(message);
    });

    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      developer.log(
        'Initial notification: ${initialMessage.notification?.title}',
        name: 'push',
      );
      onNotificationOpened?.call(initialMessage);
    }
  }
}
