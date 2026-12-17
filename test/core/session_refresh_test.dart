import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/session_manager.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// In-memory token store (the real one writes to the keychain).
class _Tokens extends TokenStore {
  _Tokens({this.access, this.refresh});

  String? access;
  String? refresh;

  @override
  String? get accessToken => access;
  @override
  String? get refreshToken => refresh;

  @override
  Future<void> save({required String accessToken, required String refreshToken}) async {
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

/// Answers every request with [status] and [body], counting calls.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.status, this.body);

  final int status;
  final Object body;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    calls++;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

SessionManager _manager(_Tokens tokens, _Adapter adapter) => SessionManager(
  tokens: tokens,
  refreshClient: () => Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = adapter,
);

const _user = {'id': 'u1', 'name': 'Sara', 'isGuest': false};

void main() {
  test('the session manager builds without reading the api client (no cycle)', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await Prefs.load();
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(_Tokens(access: 'old', refresh: 'stale')),
      ],
    );
    addTearDown(container.dispose);
    container.read(apiClientProvider);
    // Sends a real request: a local backend rejects the stale token, and with
    // no backend the connection fails; either way the result is null, never
    // a CircularDependencyError.
    await expectLater(container.read(sessionManagerProvider).refresh(), completion(isNull));
  });

  test('a successful refresh stores the new pair once for concurrent callers', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final adapter = _Adapter(201, {..._toSession('a2', 'r2')});
    final m = _manager(tokens, adapter);
    final results = await Future.wait([m.refreshAccessToken(), m.refreshAccessToken()]);
    expect(results, ['a2', 'a2']);
    expect(adapter.calls, 1);
    expect((tokens.accessToken, tokens.refreshToken), ('a2', 'r2'));
  });

  test('a rejected refresh clears the tokens and reports expiry', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final m = _manager(tokens, _Adapter(401, {'code': 'REFRESH_REVOKED', 'message': 'no'}));
    final expired = expectLater(m.expired, emits(null));
    expect(await m.refresh(), isNull);
    await expired;
    expect(tokens.refreshToken, isNull);
  });

  test('a refresh refused for a ban clears the tokens and reports the block, not expiry', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final m = _manager(
      tokens,
      _Adapter(403, {
        'statusCode': 403,
        'code': 'ACCOUNT_SUSPENDED_REASON',
        'message': 'suspended',
        'params': {'reason': 'spam'},
      }),
    );
    var expired = 0;
    final sub = m.expired.listen((_) => expired++);
    addTearDown(sub.cancel);
    final blocked = expectLater(m.blocked, emits('spam'));
    expect(await m.refresh(), isNull);
    await blocked;
    expect(expired, 0);
    expect((tokens.accessToken, tokens.refreshToken), (null, null));
  });

  test('a refresh that cannot reach the server keeps the session', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final m = SessionManager(
      tokens: tokens,
      refreshClient: () =>
          Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = _Offline(),
    );
    var expired = 0;
    final sub = m.expired.listen((_) => expired++);
    addTearDown(sub.cancel);

    expect(await m.refresh(), isNull);
    // The request that asked for the refresh reports it could not be
    // re-authorised. With the tokens intact that is a network blip: a guest
    // signed out here could never get the account back.
    m.notifyExpired();
    await Future<void>.delayed(Duration.zero);

    expect(expired, 0);
    expect((tokens.accessToken, tokens.refreshToken), ('old', 'r1'));
  });

  test('a request with no refresh token left reports the session over', () async {
    final m = _manager(_Tokens(), _Adapter(200, const {}));
    final expired = expectLater(m.expired, emits(null));
    expect(await m.refresh(), isNull);
    m.notifyExpired();
    await expired;
  });

  group('refreshIfExpired', () {
    String jwt(DateTime exp) {
      String part(Map<String, Object> m) =>
          base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
      return '${part({'alg': 'RS256'})}.${part({'exp': exp.millisecondsSinceEpoch ~/ 1000})}.sig';
    }

    test('refreshes an access token past its exp', () async {
      final tokens = _Tokens(
        access: jwt(DateTime.now().subtract(const Duration(minutes: 1))),
        refresh: 'r1',
      );
      final adapter = _Adapter(201, {..._toSession('a2', 'r2')});
      await _manager(tokens, adapter).refreshIfExpired();
      expect(adapter.calls, 1);
      expect(tokens.accessToken, 'a2');
    });

    test('refreshes one about to expire and one it cannot read', () async {
      for (final access in [jwt(DateTime.now().add(const Duration(seconds: 5))), 'opaque']) {
        final tokens = _Tokens(access: access, refresh: 'r1');
        final adapter = _Adapter(201, {..._toSession('a2', 'r2')});
        await _manager(tokens, adapter).refreshIfExpired();
        expect(adapter.calls, 1, reason: access);
      }
    });

    test('leaves a live token and a missing one alone', () async {
      final live = jwt(DateTime.now().add(const Duration(hours: 5)));
      for (final tokens in [_Tokens(access: live, refresh: 'r1'), _Tokens()]) {
        final adapter = _Adapter(201, {..._toSession('a2', 'r2')});
        await _manager(tokens, adapter).refreshIfExpired();
        expect(adapter.calls, 0);
      }
    });
  });

  test('an unreadable answer expires the session instead of throwing', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final m = _manager(tokens, _Adapter(201, {'unexpected': true}));
    expect(await m.refresh(), isNull);
    expect(tokens.refreshToken, isNull);
  });
}

/// The request never reaches a server.
class _Offline implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) =>
      Future.error(DioException.connectionError(requestOptions: o, reason: 'offline'));

  @override
  void close({bool force = false}) {}
}

Map<String, Object> _toSession(String access, String refresh) => {
  'user': _user,
  'accessToken': access,
  'refreshToken': refresh,
};
