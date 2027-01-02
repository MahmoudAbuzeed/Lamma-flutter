import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/push/push_notification_service.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/pump_screen.dart';

/// A session in memory (the real store reads the keychain).
class _Tokens extends TokenStore {
  bool cleared = false;

  @override
  String? get accessToken => cleared ? null : 'a';
  @override
  String? get refreshToken => cleared ? null : 'r';
  @override
  Future<void> clear() async => cleared = true;
}

/// The real controller, starting signed in.
class _Auth extends FixedAuth {
  _Auth() : super(memberAuth());

  void signInAgain() => state = memberAuth();
}

class _Repo implements AuthRepository {
  _Repo(this.calls);

  final List<String> calls;

  @override
  Future<void> logout({String? refreshToken, bool everywhere = false}) async =>
      calls.add('logout $refreshToken');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Api implements ApiClient {
  _Api(this.calls);

  final List<String> calls;

  @override
  Future<T> post<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    Map<String, dynamic>? query,
    CancelToken? cancel,
    bool auth = true,
    bool retryable = false,
  }) async {
    calls.add('POST $path');
    return parse(null);
  }

  @override
  Future<T> delete<T>(
    String path, {
    required T Function(dynamic json) parse,
    Object? data,
    bool auth = true,
  }) async {
    calls.add('DELETE $path');
    return parse(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Push implements PushNotificationService {
  @override
  String? get fcmToken => 'fcm-1';

  @override
  Stream<String?> get tokenChanges => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('signing out takes the phone off the push list, then ends the session', () async {
    SharedPreferences.setMockInitialValues({'locale': 'en'});
    final prefs = await Prefs.load();
    final calls = <String>[];
    final tokens = _Tokens();
    final analytics = SilentAnalytics();
    when(analytics.flush).thenAnswer((_) async {});
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(tokens),
        authRepositoryProvider.overrideWithValue(_Repo(calls)),
        apiClientProvider.overrideWithValue(_Api(calls)),
        pushNotificationServiceProvider.overrideWithValue(_Push()),
        analyticsProvider.overrideWithValue(analytics),
        authControllerProvider.overrideWith(_Auth.new),
        featureFlagsControllerProvider.overrideWithBuild(
          (_, _) => const FeatureFlags({FlagKeys.push: true}),
        ),
      ],
    );
    addTearDown(container.dispose);
    // The app keeps the push list in step from its first frame; it follows who is signed in.
    container.listen(pushDevicesProvider, (_, _) {});
    await Future<void>.delayed(Duration.zero);
    expect(calls, ['POST /push/devices']);

    final auth = container.read(authControllerProvider.notifier) as _Auth;
    await auth.signOut();
    expect(calls, ['POST /push/devices', 'DELETE /push/devices/fcm-1', 'logout r']);
    expect(tokens.cleared, isTrue);
    expect(
      container.read(authControllerProvider),
      isA<SignedOut>().having((s) => s.reason, 'reason', SignOutReason.userAction),
    );

    // The same account on the same phone is put back on the list.
    auth.signInAgain();
    await Future<void>.delayed(Duration.zero);
    expect(calls.last, 'POST /push/devices');
    expect(calls.where((c) => c == 'POST /push/devices'), hasLength(2));
  });
}
