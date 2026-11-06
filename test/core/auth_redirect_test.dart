import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/user.dart';
import 'package:lamma/core/router/auth_redirect.dart';
import 'package:lamma/core/router/routes.dart';

SignedIn _signedIn({bool guest = false}) => SignedIn(
  Session(
    user: User(id: 'u1', name: 'Tester', isGuest: guest),
    accessToken: 'a',
    refreshToken: 'r',
  ),
);

RedirectDecision _decide(
  AuthState auth,
  String location, {
  bool splashOpen = true,
  bool onboarded = true,
  String? pending,
}) {
  final uri = Uri.parse(location);
  return authRedirect(
    auth: auth,
    uri: uri,
    matchedLocation: uri.path,
    splashOpen: splashOpen,
    onboarded: onboarded,
    pending: pending,
  );
}

void main() {
  group('auth redirect', () {
    test('holds everything on the splash while auth is unknown', () {
      expect(_decide(const AuthUnknown(), Routes.home).location, Routes.splash);
      expect(_decide(const AuthUnknown(), Routes.splash).location, isNull);
    });

    test('keeps the splash up until its animation opens the gate', () {
      expect(_decide(_signedIn(), Routes.splash, splashOpen: false).location, isNull);
    });

    test('signed out: onboarding first, then auth', () {
      expect(_decide(const SignedOut(), Routes.home, onboarded: false).location, Routes.onboarding);
      expect(_decide(const SignedOut(), Routes.home).location, Routes.auth);
      expect(_decide(const SignedOut(), Routes.login).location, isNull);
    });

    test('signed out: remembers the whole link, query included', () {
      final d = _decide(const SignedOut(), '/r/ABCD?i=xyz');
      expect(d.location, Routes.auth);
      expect(d.rememberPending, '/r/ABCD?i=xyz');
      expect(_decide(const SignedOut(), Routes.splash).rememberPending, isNull);
    });

    test('signing in replays the remembered link once', () {
      final d = _decide(_signedIn(), Routes.auth, pending: '/r/ABCD?i=xyz');
      expect(d.location, '/r/ABCD?i=xyz');
      expect(d.consumePending, isTrue);
      expect(_decide(_signedIn(), Routes.auth).location, Routes.home);
    });

    test('a guest who did not ask to sign in is sent home from the auth screens', () {
      expect(_decide(_signedIn(guest: true), Routes.auth).location, Routes.home);
      expect(_decide(_signedIn(guest: true), Routes.login).location, Routes.home);
    });

    test('a guest who tapped "Sign in" may use every auth screen', () {
      final guest = _signedIn(guest: true);
      expect(_decide(guest, Routes.authUpgrade).location, isNull);
      expect(_decide(guest, '${Routes.login}?upgrade=1').location, isNull);
      expect(_decide(guest, '${Routes.otp}?email=a%40b.c&upgrade=1').location, isNull);
    });

    test('the member the guest became stays put until the auth screens pop', () {
      expect(_decide(_signedIn(), '${Routes.otp}?upgrade=1').location, isNull);
    });

    test('ordinary screens pass through', () {
      expect(_decide(_signedIn(guest: true), Routes.discover).location, isNull);
      expect(_decide(_signedIn(), '/quiz/q1').location, isNull);
    });
  });

  group('routes', () {
    test('discover list and auth upgrade', () {
      expect(Routes.discoverList('forYou'), '/discover/list?feed=forYou');
      expect(Uri.parse(Routes.authUpgrade).queryParameters['upgrade'], '1');
    });
  });
}
