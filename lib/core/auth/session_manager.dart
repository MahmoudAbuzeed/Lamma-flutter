import 'dart:async';

import 'package:dio/dio.dart';

import '../network/api_client.dart';
import '../network/api_exception.dart';
import '../storage/token_store.dart';
import 'jwt_expiry.dart';
import 'user.dart';

/// Owns the token pair and the single-flight refresh. Everything that needs a
/// token (the API client, the socket) reads it from here.
class SessionManager {
  SessionManager({required this.tokens, required this._refreshClient});

  final TokenStore tokens;
  final Dio Function() _refreshClient;

  Future<Session?>? _inFlight;
  final _expired = StreamController<void>.broadcast();

  /// Fires when a refresh fails for good: the app must sign out.
  Stream<void> get expired => _expired.stream;

  String? get accessToken => tokens.accessToken;

  Future<void> save(Session session) =>
      tokens.save(accessToken: session.accessToken, refreshToken: session.refreshToken);

  Future<void> clear() => tokens.clear();

  /// Rotates the pair. Concurrent callers share one request; refresh tokens
  /// are single-use so a second request would be rejected.
  Future<String?> refreshAccessToken() async {
    final s = await refresh();
    return s?.accessToken;
  }

  Future<Session?> refresh() => _inFlight ??= _doRefresh().whenComplete(() => _inFlight = null);

  /// Refreshes the access token when it has expired or is about to. For calls
  /// the interceptor never refreshes after, because their 401 means bad
  /// credentials rather than a stale token.
  Future<void> refreshIfExpired({Duration leeway = const Duration(seconds: 30)}) async {
    final token = tokens.accessToken;
    if (token == null) return;
    final expiry = jwtExpiry(token);
    if (expiry != null && expiry.isAfter(DateTime.now().toUtc().add(leeway))) return;
    await refresh();
  }

  Future<Session?> _doRefresh() async {
    final refreshToken = tokens.refreshToken;
    if (refreshToken == null) return null;
    try {
      final res = await _refreshClient().post<dynamic>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      final session = Session.fromJson(res.data as Map<String, dynamic>);
      await save(session);
      return session;
    } on DioException catch (e) {
      final mapped = ApiClient.mapDioError(e);
      // Only a definitive rejection kills the session; a network blip does not.
      if (mapped is! ApiNetworkError && mapped is! ApiTimeout) await _expire();
      return null;
    } on Object {
      // An unreadable answer: the server may already have spent the
      // single-use refresh token, so keeping it would fail the same way.
      await _expire();
      return null;
    }
  }

  Future<void> _expire() async {
    await clear();
    _expired.add(null);
  }

  /// A request could not be re-authorised. That ends the session only when no
  /// refresh token is left: a refresh that failed for lack of network kept its
  /// tokens, and signing a guest out would lose their account for good.
  void notifyExpired() {
    if (tokens.refreshToken == null) _expired.add(null);
  }
}
