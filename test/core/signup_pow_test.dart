import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/signup_pow.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What the server builds: the hash of the salt and a secret number.
Map<String, dynamic> _challenge(
  int secret, {
  int max = 5000,
  String salt = 'a1b2c3.9999999999999',
}) => {
  'enabled': true,
  'challenge': {
    'algorithm': 'SHA-256',
    'challenge': sha256.convert(utf8.encode('$salt$secret')).toString(),
    'salt': salt,
    'maxnumber': max,
    'signature': 'signed-by-server',
  },
};

Map<String, dynamic> _decode(String solution) =>
    jsonDecode(utf8.decode(base64.decode(solution))) as Map<String, dynamic>;

/// Nobody is signed in (the real store reads the keychain).
class _NoTokens extends TokenStore {
  @override
  String? get accessToken => null;
  @override
  String? get refreshToken => null;
}

/// Records what `register` was sent; the server's answers are scripted.
class _Repo implements AuthRepository {
  _Repo(this.challenge);

  final Map<String, dynamic> challenge;
  final List<String> calls = [];
  String? sentSolution;

  @override
  Future<Map<String, dynamic>> powChallenge() async {
    calls.add('challenge');
    return challenge;
  }

  @override
  Future<Object> register({
    required String name,
    required String email,
    required String password,
    required bool ageConfirmed,
    String? locale,
    String? country,
    String? powSolution,
    String? turnstileToken,
  }) async {
    calls.add('register');
    sentSolution = powSolution;
    return RequiresVerificationResult(email);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ProviderContainer> _signedOut(_Repo repo) async {
  SharedPreferences.setMockInitialValues({'locale': 'en'});
  final prefs = await Prefs.load();
  final container = ProviderContainer(
    overrides: [
      prefsProvider.overrideWithValue(prefs),
      tokenStoreProvider.overrideWithValue(_NoTokens()),
      authRepositoryProvider.overrideWithValue(repo),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the challenge', () {
    test('is absent when the server asks for no proof', () {
      expect(PowChallenge.parse(const {'enabled': false}), isNull);
      expect(PowChallenge.parse(const {}), isNull);
    });

    test('is solved with the number the server hid, in the shape it verifies', () {
      final c = PowChallenge.parse(_challenge(4242))!;
      expect(_decode(solvePow(c)!), {
        'algorithm': 'SHA-256',
        'challenge': c.challenge,
        'number': 4242,
        'salt': 'a1b2c3.9999999999999',
        'signature': 'signed-by-server',
      });
    });

    test('covers both ends of the range', () {
      expect(_decode(solvePow(PowChallenge.parse(_challenge(0))!)!)['number'], 0);
      expect(_decode(solvePow(PowChallenge.parse(_challenge(5000))!)!)['number'], 5000);
    });

    test('has no answer past the range', () {
      expect(solvePow(PowChallenge.parse(_challenge(5001))!), isNull);
    });
  });

  group('email sign-up', () {
    test('asks for the challenge first and sends its solution', () async {
      final repo = _Repo(_challenge(777));
      final auth = (await _signedOut(repo)).read(authControllerProvider.notifier);
      final result = await auth.register(
        name: 'Mona',
        email: 'mona@test.local',
        password: 'Passw0rd!',
      );
      expect(result?.email, 'mona@test.local');
      expect(repo.calls, ['challenge', 'register']);
      expect(_decode(repo.sentSolution!)['number'], 777);
    });

    test('sends no proof when the server asks for none', () async {
      final repo = _Repo(const {'enabled': false});
      final auth = (await _signedOut(repo)).read(authControllerProvider.notifier);
      await auth.register(name: 'Mona', email: 'mona@test.local', password: 'Passw0rd!');
      expect(repo.calls, ['challenge', 'register']);
      expect(repo.sentSolution, isNull);
    });
  });
}
