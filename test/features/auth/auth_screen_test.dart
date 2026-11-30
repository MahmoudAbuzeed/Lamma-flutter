import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/auth/presentation/auth_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester, {
  AuthState state = const SignedOut(reason: SignOutReason.userAction),
  bool social = true,
  bool guestPlay = true,
  bool upgrade = false,
  Locale locale = en,
}) async {
  final auth = RecordingAuth(state);
  final nav = await pumpScreen(
    tester,
    const AuthScreen(),
    authController: () => auth,
    locale: locale,
    location: upgrade ? '/?upgrade=1' : '/',
    overrides: [
      socialSignInProvider.overrideWithValue(FakeSocial(google: social, apple: social)),
      flagProvider(FlagKeys.guestPlay).overrideWithValue(guestPlay),
    ],
  );
  return (nav, auth);
}

Finder _button(String label) => find.widgetWithText(LammaButton, label);
LammaButtonKind _kind(WidgetTester tester, String label) =>
    tester.widget<LammaButton>(_button(label)).kind;
double _top(WidgetTester tester, String label) => tester.getTopLeft(_button(label)).dy;

const _google = 'Continue with Google';
const _apple = 'Continue with Apple';
const _email = 'Continue with email';
const _guest = 'Continue without an account';

void main() {
  testWidgets('signing in leads; carrying on without an account is the quiet last option', (
    tester,
  ) async {
    await _pump(tester);
    expect(
      find.text('Sign in to pick up your progress, or carry on without an account.'),
      findsOne,
    );
    final order = [_google, _apple, _email, _guest].map((l) => _top(tester, l)).toList();
    expect(order, [...order]..sort());
    // Google and Apple keep their own colours, so the teal lead passes to email.
    expect(find.byType(GoogleSignInButton), findsOne);
    expect(find.byType(AppleSignInButton), findsOne);
    expect(_kind(tester, _google), LammaButtonKind.google);
    expect(_kind(tester, _apple), LammaButtonKind.apple);
    expect(_kind(tester, _email), LammaButtonKind.primary);
    expect(_kind(tester, _guest), LammaButtonKind.ghost);
    expectNoEmojiText(tester);
  });

  testWidgets('with neither Google nor Apple, email is the way the screen leads with', (
    tester,
  ) async {
    await _pump(tester, social: false);
    expect(_button(_google), findsNothing);
    expect(_button(_apple), findsNothing);
    expect(_kind(tester, _email), LammaButtonKind.primary);
  });

  Future<void> nameGuest(WidgetTester tester, String name) async {
    await tester.tap(_button(_guest));
    await settle(tester);
    expect(find.text("What's your name?"), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), name);
    await tester.tap(find.widgetWithText(LammaButton, 'OK'));
    await settle(tester);
  }

  testWidgets('continuing without an account asks a name, then makes a guest', (tester) async {
    final (nav, auth) = await _pump(tester);
    await tester.tap(_button(_guest));
    await settle(tester);
    // One letter is not a name.
    await tester.enterText(find.byType(TextFormField), 'M');
    await tester.tap(find.widgetWithText(LammaButton, 'OK'));
    await settle(tester);
    expect(find.text('Use at least 2 characters.'), findsOneWidget);
    expect(auth.calls, isEmpty);
    await tester.enterText(find.byType(TextFormField), '  Mona  ');
    await tester.tap(find.widgetWithText(LammaButton, 'OK'));
    await settle(tester);
    expect(auth.calls, ['guest Mona']);
    expect(nav, isEmpty);
  });

  testWidgets('closing the name sheet makes no guest', (tester) async {
    final (_, auth) = await _pump(tester);
    await tester.tap(_button(_guest));
    await settle(tester);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(auth.calls, isEmpty);
  });

  testWidgets('email opens log-in for someone signed out', (tester) async {
    final (nav, _) = await _pump(tester);
    await tester.tap(_button(_email));
    await settle(tester);
    expect(nav, ['/auth/login']);
  });

  for (final reason in [SignOutReason.sessionExpired, SignOutReason.signedOutEverywhere]) {
    testWidgets('after ${reason.name} it says the session ended', (tester) async {
      await _pump(tester, state: SignedOut(reason: reason));
      expect(
        find.text('Your session ended. Sign in to pick up where you left off.'),
        findsOneWidget,
      );
    });
  }

  testWidgets('with guests switched off there is no way round signing in', (tester) async {
    await _pump(tester, guestPlay: false);
    expect(_button(_guest), findsNothing);
    expect(find.textContaining('without an account'), findsNothing);
    expect(find.text('Keep your XP, streak and friends on every device'), findsOneWidget);
  });

  group('a guest who came to sign in', () {
    testWidgets('is not offered to stay a guest, and email leads to making an account', (
      tester,
    ) async {
      final (nav, _) = await _pump(tester, state: guestAuth(), upgrade: true);
      expect(find.text('Save your progress'), findsOneWidget);
      expect(_button(_guest), findsNothing);
      expect(
        find.text("Creating an account keeps everything you've earned as a guest."),
        findsOneWidget,
      );
      await tester.tap(_button(_email));
      await settle(tester);
      expect(nav, ['/auth/register?upgrade=1']);
    });

    testWidgets('Google signs them in', (tester) async {
      final (_, auth) = await _pump(tester, state: guestAuth(), upgrade: true);
      await tester.tap(_button(_google));
      await settle(tester);
      expect(auth.calls, ['google']);
      expect(auth.state.isGuest, isFalse);
    });
  });

  testWidgets('closing the Google sheet is not an error', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.socialSucceeds = false;
    await tester.tap(_button(_google));
    await settle(tester);
    expect(auth.calls, ['google']);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a failure is said, and the buttons work again', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.fail = const ApiNetworkError();
    await nameGuest(tester, 'Mona');
    expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
    // The message floats over the bottom of the screen until it leaves.
    await tester.pump(const Duration(seconds: 5));
    await settle(tester);
    await nameGuest(tester, 'Mona');
    expect(auth.calls, ['guest Mona', 'guest Mona']);
    expect(auth.state.isGuest, isTrue);
  });

  for (final locale in [arEG, en]) {
    testWidgets('four ways in fit a short phone at a large text size (${locale.languageCode})', (
      tester,
    ) async {
      await _pump(tester, locale: locale);
      tester.view.physicalSize = const Size(360 * 3, 640 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await settle(tester);
      expect(tester.takeException(), isNull);
      // Too tall for the screen, so it scrolls instead of overflowing.
      await tester.scrollUntilVisible(_button(locale == en ? _guest : 'كمّل من غير حساب'), 100);
      expect(tester.takeException(), isNull);
    });
  }
}
