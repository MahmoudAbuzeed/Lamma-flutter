import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/social_sign_in.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('com.aboutyou.dart_packages.sign_in_with_apple');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('passes the exact nonce to Apple and returns the token and single-use code', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'performAuthorizationRequest');
      final request = (call.arguments as List).single as Map;
      expect(request['nonce'], 'a+B/=');
      return {'type': 'appleid', 'identityToken': 'token', 'authorizationCode': 'one-time-code'};
    });
    expect(await SocialSignIn().apple(nonce: 'a+B/='), (
      identityToken: 'token',
      authorizationCode: 'one-time-code',
      fullName: null,
    ));
  });

  test('stops when Apple returns an incomplete credential', () async {
    for (final response in [
      {'type': 'appleid', 'identityToken': 'token', 'authorizationCode': ''},
      {'type': 'appleid', 'authorizationCode': 'one-time-code'},
    ]) {
      messenger.setMockMethodCallHandler(channel, (_) async => response);
      await expectLater(SocialSignIn().apple(nonce: 'nonce'), throwsStateError);
    }
  });
}
