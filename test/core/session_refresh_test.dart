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

  test('an unreadable answer expires the session instead of throwing', () async {
    final tokens = _Tokens(access: 'old', refresh: 'r1');
    final m = _manager(tokens, _Adapter(201, {'unexpected': true}));
    expect(await m.refresh(), isNull);
    expect(tokens.refreshToken, isNull);
  });
}

Map<String, Object> _toSession(String access, String refresh) => {
  'user': _user,
  'accessToken': access,
  'refreshToken': refresh,
};
