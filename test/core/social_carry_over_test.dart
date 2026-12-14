import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/jwt_expiry.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:mocktail/mocktail.dart';

typedef _AppleChallenge = ({String challengeId, String nonce});

class _MockApi extends Mock implements ApiClient;

String _part(Map<String, Object> m) =>
    base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');

void main() {
  group('jwtExpiry', () {
    test('reads exp as UTC seconds', () {
      final token = '${_part({'alg': 'RS256'})}.${_part({'sub': 'u1', 'exp': 1800000000})}.sig';
      expect(jwtExpiry(token), DateTime.utc(2027, 1, 15, 8));
    });

    test('is null for anything it cannot read', () {
      for (final token in [
        'opaque',
        'a.b',
        'a.%%%.c',
        '${_part({'alg': 'RS256'})}.${_part({'sub': 'u1'})}.sig',
        '${_part({'alg': 'RS256'})}.${base64Url.encode(utf8.encode('[1]'))}.sig',
      ]) {
        expect(jwtExpiry(token), isNull, reason: token);
      }
    });
  });

  test('an anonymous Apple challenge needs an ID and a nonce', () async {
    final api = _MockApi();
    final repo = AuthRepository(api);
    var response = {'challengeId': 'attempt', 'nonce': 'a+B/='};
    when(
      () => api.post<_AppleChallenge>(
        '/auth/apple/challenge',
        auth: false,
        parse: any(named: 'parse'),
      ),
    ).thenAnswer((invocation) async {
      final parse = invocation.namedArguments[#parse] as _AppleChallenge Function(dynamic);
      return parse(response);
    });
    expect(await repo.appleChallenge(), (challengeId: 'attempt', nonce: 'a+B/='));
    for (final invalid in [
      {'challengeId': 'attempt'},
      {'nonce': 'nonce'},
      {'challengeId': 'attempt', 'nonce': '  '},
      {'challengeId': '', 'nonce': 'nonce'},
    ]) {
      response = invalid;
      await expectLater(repo.appleChallenge(), throwsFormatException);
    }
  });

  group('social sign-in carries a guest over only with its bearer', () {
    late _MockApi api;
    late AuthRepository repo;
    final calls = <(String, bool, Object?)>[];

    setUp(() {
      calls.clear();
      api = _MockApi();
      repo = AuthRepository(api);
      when(
        () => api.post<SocialSignInResult>(
          any(),
          data: any(named: 'data'),
          auth: any(named: 'auth'),
          parse: any(named: 'parse'),
        ),
      ).thenAnswer((inv) async {
        calls.add((
          inv.positionalArguments.first as String,
          inv.namedArguments[#auth] as bool,
          inv.namedArguments[#data],
        ));
        throw StateError('not needed');
      });
    });

    Future<void> run(Future<Object?> Function() call) async {
      await expectLater(call(), throwsStateError);
    }

    test('Google', () async {
      await run(() => repo.google(idToken: 'id', guestUserId: 'g1'));
      await run(() => repo.google(idToken: 'id'));
      expect(calls.map((c) => (c.$1, c.$2)), [
        ('/auth/google/mobile', true),
        ('/auth/google/mobile', false),
      ]);
      expect(calls.map((c) => c.$3), [
        {'idToken': 'id', 'guestUserId': 'g1'},
        {'idToken': 'id'},
      ]);
    });

    test('Apple', () async {
      const credentials = {
        'identityToken': 'it',
        'challengeId': 'challenge',
        'authorizationCode': 'code',
      };
      await run(
        () => repo.apple(
          identityToken: 'it',
          challengeId: 'challenge',
          authorizationCode: 'code',
          guestUserId: 'g1',
          ageConfirmed: true,
          fullName: 'Mona',
        ),
      );
      await run(
        () => repo.apple(identityToken: 'it', challengeId: 'challenge', authorizationCode: 'code'),
      );
      expect(calls.map((c) => (c.$1, c.$2)), [
        ('/auth/apple/mobile', true),
        ('/auth/apple/mobile', false),
      ]);
      expect(calls.map((c) => c.$3), [
        {...credentials, 'fullName': 'Mona', 'guestUserId': 'g1', 'ageConfirmed': true},
        credentials,
      ]);
    });
  });
}
