import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Access and refresh tokens in the keychain, mirrored in memory so the
/// request path never waits on disk.
class TokenStore {
  TokenStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            aOptions: AndroidOptions.defaultOptions,
          );

  final FlutterSecureStorage _storage;

  static const _access = 'lamma.access_token';
  static const _refresh = 'lamma.refresh_token';

  String? _accessToken;
  String? _refreshToken;

  String? get accessToken => _accessToken;
  String? get refreshToken => _refreshToken;
  bool get hasSession => _refreshToken != null;

  /// Why the last [load] could not read the keychain, if it could not.
  Object? loadError;

  /// A keychain that cannot be read (a locked device, a restored backup) starts
  /// the app signed out instead of stopping it at the launch screen. The stored
  /// tokens are left alone, so the next launch that can read them signs back in.
  Future<void> load() async {
    loadError = null;
    try {
      final access = await _storage.read(key: _access);
      final refresh = await _storage.read(key: _refresh);
      _accessToken = access;
      _refreshToken = refresh;
    } on PlatformException catch (e) {
      _accessToken = null;
      _refreshToken = null;
      loadError = e;
    }
  }

  Future<void> save({required String accessToken, required String refreshToken}) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
    await _storage.write(key: _access, value: accessToken);
    await _storage.write(key: _refresh, value: refreshToken);
  }

  /// Debug helper: makes the next request fail with 401 to exercise refresh.
  void corruptAccessToken() => _accessToken = 'corrupt.${_accessToken ?? ''}';

  Future<void> clear() async {
    _accessToken = null;
    _refreshToken = null;
    await _storage.delete(key: _access);
    await _storage.delete(key: _refresh);
  }
}
