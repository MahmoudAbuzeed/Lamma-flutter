import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/interceptors/auth_interceptor.dart';

/// 401 for the stale token, 200 for any other; remembers what it was asked.
class _Server implements HttpClientAdapter {
  final List<String> seen = [];

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async {
    final bearer = o.headers['Authorization'];
    seen.add('${o.uri.path} $bearer');
    final stale = bearer == 'Bearer stale';
    return ResponseBody.fromString(
      jsonEncode(stale ? {'code': 'UNAUTHORIZED', 'message': 'no'} : {'ok': true}),
      stale ? 401 : 200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _Harness {
  _Harness({this.refreshWorks = true}) {
    final options = BaseOptions(baseUrl: 'http://api.test/api');
    final bare = Dio(options)..httpClientAdapter = server;
    dio = Dio(options)
      ..httpClientAdapter = server
      ..interceptors.add(
        AuthInterceptor(
          accessToken: () => token,
          refresh: () async {
            refreshes++;
            if (!refreshWorks) return null;
            return token = 'fresh';
          },
          onSessionExpired: () => expired++,
          retryClient: bare,
        ),
      );
  }

  final bool refreshWorks;
  final server = _Server();
  late final Dio dio;
  String? token = 'stale';
  int refreshes = 0;
  int expired = 0;
}

void main() {
  for (final path in [
    '/auth/guest/upgrade',
    '/auth/guest/upgrade/verify',
    '/auth/guest/upgrade/resend',
    '/auth/me',
    '/quizzes/q1/plays',
  ]) {
    test('a stale token on $path is refreshed once and the call retried', () async {
      final h = _Harness();
      final res = await h.dio.post<dynamic>(path);
      expect(res.statusCode, 200);
      expect(h.refreshes, 1);
      expect(h.server.seen, ['/api$path Bearer stale', '/api$path Bearer fresh']);
      expect(h.expired, 0);
    });
  }

  for (final path in ['/auth/guest', '/auth/login', '/auth/register', '/auth/verify-otp']) {
    test('a 401 from $path is the answer, not a stale token', () async {
      final h = _Harness();
      await expectLater(
        h.dio.post<dynamic>(path),
        throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 401)),
      );
      expect(h.refreshes, 0);
      expect(h.server.seen, hasLength(1));
    });
  }

  test('when the refresh gives nothing the call fails and the session is reported', () async {
    final h = _Harness(refreshWorks: false);
    await expectLater(h.dio.get<dynamic>('/auth/me'), throwsA(isA<DioException>()));
    expect(h.refreshes, 1);
    expect(h.expired, 1);
  });

  for (final (path, body, reason) in [
    (
      '/auth/me',
      {
        'code': 'ACCOUNT_SUSPENDED_REASON',
        'params': {'reason': 'spam'},
      },
      'spam',
    ),
    ('/auth/login', {'code': 'ACCOUNT_SUSPENDED'}, null),
  ]) {
    test('a ban on $path is reported once, with its reason, and never refreshed', () async {
      final blocked = <String?>[];
      var refreshes = 0;
      final options = BaseOptions(baseUrl: 'http://api.test/api');
      final server = _Answer(403, body);
      final dio = Dio(options)
        ..httpClientAdapter = server
        ..interceptors.add(
          AuthInterceptor(
            accessToken: () => 'live',
            refresh: () async {
              refreshes++;
              return 'fresh';
            },
            onSessionExpired: () {},
            onAccountBlocked: blocked.add,
            retryClient: Dio(options)..httpClientAdapter = server,
          ),
        );
      await expectLater(
        dio.post<dynamic>(path),
        throwsA(isA<DioException>().having((e) => e.response?.statusCode, 'status', 403)),
      );
      expect(blocked, [reason]);
      expect(refreshes, 0);
    });
  }

  test('a 403 for anything else is not a ban', () async {
    final blocked = <String?>[];
    final options = BaseOptions(baseUrl: 'http://api.test/api');
    final server = _Answer(403, {'code': 'NOT_HOST'});
    final dio = Dio(options)
      ..httpClientAdapter = server
      ..interceptors.add(
        AuthInterceptor(
          accessToken: () => 'live',
          refresh: () async => 'fresh',
          onSessionExpired: () {},
          onAccountBlocked: blocked.add,
          retryClient: Dio(options)..httpClientAdapter = server,
        ),
      );
    await expectLater(dio.post<dynamic>('/rooms/r1/close'), throwsA(isA<DioException>()));
    expect(blocked, isEmpty);
  });

  test('a call marked as needing no token is left alone', () async {
    final h = _Harness()..token = null;
    final res = await h.dio.get<dynamic>(
      '/feature-flags',
      options: Options(extra: {AuthInterceptor.extraNoAuth: true}),
    );
    expect(res.statusCode, 200);
    expect(h.server.seen, ['/api/feature-flags null']);
  });
}

/// Answers every request with [status] and [body].
class _Answer implements HttpClientAdapter {
  _Answer(this.status, this.body);

  final int status;
  final Object body;

  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) async =>
      ResponseBody.fromString(
        jsonEncode(body),
        status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );

  @override
  void close({bool force = false}) {}
}
