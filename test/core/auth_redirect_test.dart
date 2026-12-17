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
  bool chooseAppMode = false,
}) {
  final uri = Uri.parse(location);
  return authRedirect(
    auth: auth,
    uri: uri,
    matchedLocation: uri.path,
    splashOpen: splashOpen,
    onboarded: onboarded,
    pending: pending,
    chooseAppMode: chooseAppMode,
  );
}

void main() {
  group('auth redirect', () {
    test('holds everything on the splash while auth is unknown', () {
      expect(_decide(const AuthUnknown(), Routes.home).location, Routes.splash);
      expect(_decide(const AuthUnknown(), Routes.splash).location, isNull);
    });

    test('a link that launched the app is remembered until the session is known', () {
      final d = _decide(const AuthUnknown(), '/r/ABCD?i=xyz');
      expect(d.location, Routes.splash);
      expect(d.rememberPending, '/r/ABCD?i=xyz');
      expect(_decide(const AuthUnknown(), Routes.splash).rememberPending, isNull);
      // The session resolves on the splash; the link opens instead of Home.
      final next = _decide(_signedIn(), Routes.splash, pending: d.rememberPending);
      expect(next.location, '/r/ABCD?i=xyz');
      expect(next.consumePending, isTrue);
    });

    test('keeps the splash up until its animation opens the gate', () {
      expect(_decide(_signedIn(), Routes.splash, splashOpen: false).location, isNull);
    });

    test('a blocked account goes to the blocked screen from anywhere, keeping no link', () {
      const blocked = SignedOut(reason: SignOutReason.blocked, banReason: 'spam');
      for (final loc in [Routes.home, Routes.auth, Routes.login, '/r/123456?i=x']) {
        final d = _decide(blocked, loc);
        expect(d.location, Routes.blocked, reason: loc);
        expect(d.rememberPending, isNull);
      }
      expect(_decide(blocked, Routes.blocked).location, isNull);
      // Once read, the way in is the ordinary one again.
      expect(_decide(const SignedOut(), Routes.blocked).location, isNull);
      expect(_decide(const SignedOut(), Routes.home).location, Routes.auth);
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

    test('a chosen sign-out forgets the page it was made from', () {
      const out = SignedOut(reason: SignOutReason.userAction);
      expect(_decide(out, Routes.me).rememberPending, isNull);
      expect(_decide(out, Routes.me).location, Routes.auth);
      const deleted = SignedOut(reason: SignOutReason.accountDeleted);
      expect(_decide(deleted, Routes.settings).rememberPending, isNull);
      const lapsed = SignedOut(reason: SignOutReason.sessionExpired);
      expect(_decide(lapsed, Routes.me).rememberPending, Routes.me);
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

    test('the guest the intro makes leaves it: a link first, else the doors or Home', () {
      // No sign-in screen between the intro and the app.
      final guest = _signedIn(guest: true);
      expect(_decide(guest, Routes.onboarding).location, Routes.home);
      expect(_decide(guest, Routes.onboarding, chooseAppMode: true).location, Routes.chooseAppMode);
      final invited = _decide(guest, Routes.onboarding, pending: '/r/ABCD?i=xyz');
      expect(invited.location, '/r/ABCD?i=xyz');
      expect(invited.consumePending, isTrue);
    });

    test('a guest who tapped "Sign in" may use every auth screen', () {
      final guest = _signedIn(guest: true);
      expect(_decide(guest, Routes.authUpgrade).location, isNull);
      expect(_decide(guest, '${Routes.login}?upgrade=1').location, isNull);
      expect(_decide(guest, '${Routes.otp}?email=a%40b.c&upgrade=1').location, isNull);
      expect(_decide(guest, Routes.registerUpgrade).location, isNull);
      expect(_decide(guest, '${Routes.otp}?claim=1&email=a%40b.c&upgrade=1').location, isNull);
    });

    test('the member the guest became stays put until the auth screens pop', () {
      expect(_decide(_signedIn(), '${Routes.otp}?upgrade=1').location, isNull);
    });

    test('ordinary screens pass through', () {
      expect(_decide(_signedIn(guest: true), Routes.discover).location, isNull);
      expect(_decide(_signedIn(), '/quiz/q1').location, isNull);
    });
  });

  group('the two doors', () {
    test('the first way into the app leads to them', () {
      expect(
        _decide(_signedIn(), Routes.splash, chooseAppMode: true).location,
        Routes.chooseAppMode,
      );
      expect(
        _decide(_signedIn(guest: true), Routes.auth, chooseAppMode: true).location,
        Routes.chooseAppMode,
      );
    });

    test('an invite reaches its room before the doors', () {
      final d = _decide(_signedIn(), Routes.auth, pending: '/r/ABCD?i=xyz', chooseAppMode: true);
      expect(d.location, '/r/ABCD?i=xyz');
      expect(d.consumePending, isTrue);
      expect(_decide(_signedIn(), '/r/ABCD', chooseAppMode: true).location, isNull);
    });

    test('Home waits behind them, and only Home', () {
      expect(_decide(_signedIn(), Routes.home, chooseAppMode: true).location, Routes.chooseAppMode);
      expect(_decide(_signedIn(), Routes.chooseAppMode, chooseAppMode: true).location, isNull);
      expect(_decide(_signedIn(), Routes.discover, chooseAppMode: true).location, isNull);
      expect(_decide(_signedIn(), '/quiz/q1', chooseAppMode: true).location, isNull);
    });

    test('a guest signing in is not interrupted by them', () {
      expect(
        _decide(_signedIn(guest: true), Routes.authUpgrade, chooseAppMode: true).location,
        isNull,
      );
    });

    test('once chosen they do not come back', () {
      expect(_decide(_signedIn(), Routes.home).location, isNull);
      expect(_decide(_signedIn(), Routes.chooseAppMode).location, Routes.home);
      expect(_decide(_signedIn(), Routes.splash).location, Routes.home);
    });

    test('signed out, they wait for the sign-in like any other screen', () {
      final d = _decide(const SignedOut(), Routes.chooseAppMode);
      expect(d.location, Routes.auth);
      expect(d.rememberPending, Routes.chooseAppMode);
    });
  });

  group('the old Together path', () {
    test('opens Home on the party side', () {
      final d = _decide(_signedIn(), Routes.live);
      expect(d.location, Routes.home);
      expect(d.enterParty, isTrue);
      // Entering party is itself the choice: Home no longer asks.
      expect(_decide(_signedIn(), Routes.home).location, isNull);
    });

    test('never picks a side for someone who is not signed in', () {
      final d = _decide(const SignedOut(), Routes.live);
      expect(d.location, Routes.auth);
      expect(d.enterParty, isFalse);
      expect(d.rememberPending, Routes.live);
    });

    test('no other screen picks a side', () {
      for (final loc in [Routes.home, Routes.discover, Routes.chooseAppMode, '/r/ABCD']) {
        expect(_decide(_signedIn(), loc, chooseAppMode: true).enterParty, isFalse, reason: loc);
      }
    });
  });

  group('routes', () {
    test('discover list and auth upgrade', () {
      expect(Routes.discoverList('forYou'), '/discover/list?feed=forYou');
      expect(Uri.parse(Routes.authUpgrade).queryParameters['upgrade'], '1');
    });
  });
}
