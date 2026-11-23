import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:mocktail/mocktail.dart';

class _Keychain extends Mock implements FlutterSecureStorage;

void main() {
  late _Keychain keychain;
  late TokenStore store;

  setUp(() {
    keychain = _Keychain();
    store = TokenStore(keychain);
  });

  void stored({String? access, String? refresh}) {
    when(() => keychain.read(key: 'lamma.access_token')).thenAnswer((_) async => access);
    when(() => keychain.read(key: 'lamma.refresh_token')).thenAnswer((_) async => refresh);
  }

  test('loads the stored pair', () async {
    stored(access: 'a', refresh: 'r');
    await store.load();
    expect(store.accessToken, 'a');
    expect(store.refreshToken, 'r');
    expect(store.hasSession, isTrue);
    expect(store.loadError, isNull);
  });

  test('an empty keychain is no session', () async {
    stored();
    await store.load();
    expect(store.hasSession, isFalse);
    expect(store.loadError, isNull);
  });

  test('a keychain that cannot be read starts signed out and keeps what is stored', () async {
    final failure = PlatformException(code: '-25308', message: 'interaction not allowed');
    when(() => keychain.read(key: any(named: 'key'))).thenThrow(failure);
    await store.load();
    expect(store.hasSession, isFalse);
    expect(store.accessToken, isNull);
    expect(store.loadError, failure);
    verifyNever(() => keychain.delete(key: any(named: 'key')));
    verifyNever(
      () => keychain.write(
        key: any(named: 'key'),
        value: any(named: 'value'),
      ),
    );
  });

  test('a failure on the second read does not leave half a session', () async {
    when(() => keychain.read(key: 'lamma.access_token')).thenAnswer((_) async => 'a');
    when(() => keychain.read(key: 'lamma.refresh_token'))
        .thenThrow(PlatformException(code: '-25308'));
    await store.load();
    expect(store.accessToken, isNull);
    expect(store.hasSession, isFalse);
  });

  test('a later load that works clears the error', () async {
    when(() => keychain.read(key: any(named: 'key'))).thenThrow(PlatformException(code: 'x'));
    await store.load();
    expect(store.loadError, isNotNull);
    stored(access: 'a', refresh: 'r');
    await store.load();
    expect(store.loadError, isNull);
    expect(store.hasSession, isTrue);
  });
}
