import 'package:dio/dio.dart';

import '../error_codes.dart';

/// Bearer injection plus a single, serialized refresh on 401.
///
/// A [QueuedInterceptor] runs its callbacks one at a time, so concurrent 401s
/// line up behind the first refresh and then retry with the new token. Retries
/// go through [retryClient], a Dio without this interceptor, so they cannot
/// re-enter the queue.
class AuthInterceptor extends QueuedInterceptor {
  AuthInterceptor({
    required this.accessToken,
    required this.refresh,
    required this.onSessionExpired,
    required this.retryClient,
    this.onAccountBlocked,
  });

  /// Current access token (null when signed out).
  final String? Function() accessToken;

  /// Rotates the token pair; returns the new access token or null on failure.
  final Future<String?> Function() refresh;
  final void Function() onSessionExpired;
  final Dio retryClient;

  /// A 403 `ACCOUNT_SUSPENDED(_REASON)` from any route, sign-in included: the account is
  /// banned, with the moderator's reason when there is one.
  final void Function(String? banReason)? onAccountBlocked;

  static const extraNoAuth = 'lamma.noAuth';
  static const _extraUsedToken = 'lamma.usedToken';
  static const _extraRetried = 'lamma.retried';

  /// Routes that answer 401 for bad credentials rather than a stale token.
  /// Matched as whole paths: `/auth/guest/upgrade` carries the guest's bearer
  /// and must refresh like any other signed-in call.
  static const _authRoutes = [
    '/auth/refresh',
    '/auth/login',
    '/auth/register',
    '/auth/guest',
    '/auth/verify-otp',
    '/auth/resend-otp',
    '/auth/google/mobile',
    '/auth/apple/mobile',
    '/auth/forgot-password',
    '/auth/reset-password',
  ];

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (options.extra[extraNoAuth] != true) {
      final token = accessToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
        options.extra[_extraUsedToken] = token;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    final body = err.response?.data;
    if (err.response?.statusCode == 403 &&
        body is Map &&
        ErrorCodes.suspended.contains(body['code'])) {
      final params = body['params'];
      onAccountBlocked?.call(params is Map ? params['reason'] as String? : null);
      handler.next(err);
      return;
    }
    final is401 = err.response?.statusCode == 401;
    final isAuthRoute = _authRoutes.any(options.uri.path.endsWith);
    if (!is401 ||
        isAuthRoute ||
        options.extra[_extraRetried] == true ||
        options.extra[extraNoAuth] == true) {
      handler.next(err);
      return;
    }
    final used = options.extra[_extraUsedToken] as String?;
    final current = accessToken();
    String? fresh;
    if (current != null && current != used) {
      // Another request already refreshed while this one was in flight.
      fresh = current;
    } else {
      try {
        fresh = await refresh();
      } on Object {
        fresh = null;
      }
    }
    if (fresh == null) {
      onSessionExpired();
      handler.next(err);
      return;
    }
    options.extra[_extraRetried] = true;
    options.extra[_extraUsedToken] = fresh;
    options.headers['Authorization'] = 'Bearer $fresh';
    try {
      final response = await retryClient.fetch<dynamic>(options);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }
}
