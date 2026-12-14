import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/social_sign_in.dart';
import 'package:lamma/core/config/env.dart';
import 'package:lamma/core/push/push_notification_service.dart';

void main() {
  test('sign-in skips Google authentication when Play services are unavailable', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(SocialSignIn().googleAvailable, Env.googleServerClientId.isNotEmpty);
    final signIn = SocialSignIn(googleServicesAvailable: false);

    expect(signIn.googleAvailable, isFalse);
    expect(await signIn.googleIdToken(), isNull);
  });

  test('unavailable messaging skips Firebase, permission prompts and token registration', () async {
    final push = PushNotificationService(available: false);
    addTearDown(push.dispose);

    await push.initialize();

    expect(await push.permission(), PushPermission.unavailable);
    expect(await push.requestPermission(), PushPermission.unavailable);
    expect(push.fcmToken, isNull);
  });
}
