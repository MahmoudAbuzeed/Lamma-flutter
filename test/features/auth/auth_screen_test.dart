import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_repository.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/auth/social_sign_in.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/auth/presentation/auth_screen.dart';
import 'package:lamma/features/auth/presentation/widgets/phone_sign_in_form.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

const _countries = PhoneCountries(
  defaultCountry: 'EG',
  channel: 'sms',
  countries: [
    PhoneCountry.egypt,
    PhoneCountry(code: 'SA', dialCode: '+966', name: 'Saudi Arabia'),
    PhoneCountry(code: 'AE', dialCode: '+971', name: 'United Arab Emirates'),
    PhoneCountry(code: 'US', dialCode: '+1', name: 'United States'),
  ],
);

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester, {
  AuthState state = const SignedOut(reason: SignOutReason.userAction),
  bool social = true,
  bool guestPlay = true,
  bool phone = true,
  bool upgrade = false,
  Locale locale = en,
  Map<String, Object> prefs = const {},
  Locale region = const Locale('en', 'EG'),
  PhoneCountries countries = _countries,
}) async {
  final auth = RecordingAuth(state);
  tester.platformDispatcher.localeTestValue = region;
  addTearDown(tester.platformDispatcher.clearLocaleTestValue);
  final nav = await pumpScreen(
    tester,
    const AuthScreen(),
    authController: () => auth,
    locale: locale,
    prefs: prefs,
    location: upgrade ? '/?upgrade=1' : '/',
    overrides: [
      socialSignInProvider.overrideWithValue(FakeSocial(google: social, apple: social)),
      flagProvider(FlagKeys.guestPlay).overrideWithValue(guestPlay),
      flagProvider(FlagKeys.phoneAuth).overrideWithValue(phone),
      phoneCountriesProvider.overrideWith((ref) async => countries),
    ],
  );
  return (nav, auth);
}

Finder _button(String label) => find.widgetWithText(LammaButton, label);
Finder _circle(SignInMethod method) =>
    find.byWidgetPredicate((w) => w is SignInCircle && w.method == method);
Finder get _number =>
    find.descendant(of: find.byType(PhoneSignInForm), matching: find.byType(EditableText));
double _top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

const _send = 'Send code';
const _email = 'Continue with email';
const _guest = 'Continue without an account';

ApiHttpError _server(String code, int status, {Map<String, dynamic>? params, String? message}) =>
    ApiHttpError(
      ErrorEnvelope(statusCode: status, code: code, message: message ?? code, params: params),
    );

Future<void> _sendNumber(WidgetTester tester, String number) async {
  await tester.enterText(_number, number);
  await tester.tap(_button(_send));
  await settle(tester);
}

void main() {
  group('with phone sign-in on', () {
    testWidgets('the number leads, the other ways sit under it as circles, a guest is last', (
      tester,
    ) async {
      await _pump(tester);
      expect(
        find.text('Sign in to pick up your progress, or carry on without an account.'),
        findsOne,
      );
      expect(find.text('Mobile number'), findsOne);
      expect(find.text("We'll text you a code"), findsOne);
      expect(find.byIcon(LammaIcons.whatsapp), findsNothing);
      expect(find.text('or continue with'), findsOne);
      final order = [
        _number,
        _button(_send),
        _circle(SignInMethod.google),
        _button(_guest),
      ].map((f) => _top(tester, f)).toList();
      expect(order, [...order]..sort());
      // Google, Apple, email: one row, in that order, all the same size.
      final row = [
        SignInMethod.google,
        SignInMethod.apple,
        SignInMethod.email,
      ].map((m) => tester.getRect(_circle(m))).toList();
      expect(row.map((r) => r.top).toSet(), hasLength(1));
      expect(row.map((r) => r.left).toList(), [...row.map((r) => r.left)]..sort());
      expect(row.map((r) => r.size).toSet(), hasLength(1));
      expect(_button(_email), findsNothing);
      expect(tester.widget<LammaButton>(_button(_send)).kind, LammaButtonKind.primary);
      expect(tester.widget<LammaButton>(_button(_guest)).kind, LammaButtonKind.ghost);
      expectNoEmojiText(tester);
    });

    testWidgets('the circles are named for screen readers', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);
      for (final label in ['Continue with Google', 'Continue with Apple', _email]) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(isButton: true, label: label),
        );
      }
      handle.dispose();
    });

    testWidgets('sends the number in the country shown, then opens the code', (tester) async {
      final (nav, auth) = await _pump(tester);
      expect(find.text('+20'), findsOne);
      await _sendNumber(tester, '010 0123 4567');
      expect(auth.calls, ['phoneStart 01001234567 EG']);
      expect(nav, ['/auth/phone?phone=%2B201001234567&wait=60&channel=sms']);
    });

    testWidgets('says the code comes on WhatsApp when the server sends it there', (tester) async {
      await _pump(
        tester,
        countries: const PhoneCountries(
          defaultCountry: 'EG',
          channel: 'whatsapp',
          countries: [PhoneCountry.egypt],
        ),
      );
      expect(find.text("We'll send you a code on WhatsApp"), findsOne);
      expect(find.byIcon(LammaIcons.whatsapp), findsOne);
    });

    testWidgets('names no place while the server has not said where codes go', (tester) async {
      await _pump(tester, countries: PhoneCountries.fallback);
      expect(find.text("We'll send you a code"), findsOne);
      expect(find.byIcon(LammaIcons.whatsapp), findsNothing);
    });

    testWidgets("opens on the country used last, else the phone's region", (tester) async {
      await _pump(tester, prefs: {'last_phone_country': 'AE'});
      expect(find.text('+971'), findsOne);
      await _pump(tester, region: const Locale('en', 'SA'));
      expect(find.text('+966'), findsOne);
      // A region the server does not list falls back to its default.
      await _pump(tester, region: const Locale('en', 'FR'));
      expect(find.text('+20'), findsOne);
    });

    testWidgets('another country is picked from a searchable list', (tester) async {
      final (_, auth) = await _pump(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('^Country: Egypt')));
      await settle(tester);
      expect(find.text('Choose your country'), findsOne);
      await tester.enterText(
        find.descendant(of: find.byType(SearchField), matching: find.byType(EditableText)),
        'saudi',
      );
      await settle(tester);
      expect(find.text('United States'), findsNothing);
      await tester.tap(find.text('Saudi Arabia'));
      await settle(tester);
      expect(find.text('+966'), findsOne);
      await _sendNumber(tester, '050 123 4567');
      expect(auth.calls, ['phoneStart 0501234567 SA']);
    });

    testWidgets('says what is wrong with the number without asking the server', (tester) async {
      final (_, auth) = await _pump(tester);
      await tester.tap(_button(_send));
      await settle(tester);
      expect(find.text('This is required.'), findsOne);
      await _sendNumber(tester, '0100');
      expect(find.text('That number looks too short'), findsOne);
      expect(auth.calls, isEmpty);
      // Typing again clears it.
      await tester.enterText(_number, '01001');
      await settle(tester);
      expect(find.text('That number looks too short'), findsNothing);
    });

    testWidgets("the server's refusal shows under the button, and the form works again", (
      tester,
    ) async {
      final (nav, auth) = await _pump(tester);
      auth.script.fail = _server(
        'PHONE_INVALID',
        400,
        message: 'This is not a valid mobile number.',
      );
      await _sendNumber(tester, '01001234567');
      expect(find.text('This is not a valid mobile number.'), findsOne);
      expect(find.byType(SnackBar), findsNothing);
      expect(nav, isEmpty);
      await _sendNumber(tester, '01001234567');
      expect(auth.calls, hasLength(2));
      expect(nav, hasLength(1));
    });

    testWidgets('a code asked for under a minute ago still opens the code screen', (tester) async {
      final (nav, auth) = await _pump(tester);
      auth.script.fail = _server(
        'PHONE_CODE_COOLDOWN',
        429,
        params: {'seconds': 41, 'phone': '+201001234567', 'channel': 'sms'},
      );
      await _sendNumber(tester, '01001234567');
      expect(nav, ['/auth/phone?phone=%2B201001234567&wait=41&channel=sms']);
    });

    testWidgets('a cooldown from a server that names no channel opens the code all the same', (
      tester,
    ) async {
      final (nav, auth) = await _pump(tester);
      auth.script.fail = _server(
        'PHONE_CODE_COOLDOWN',
        429,
        params: {'seconds': 41, 'phone': '+201001234567'},
      );
      await _sendNumber(tester, '01001234567');
      expect(nav, ['/auth/phone?phone=%2B201001234567&wait=41']);
    });

    testWidgets('email is a circle that opens log-in', (tester) async {
      final (nav, _) = await _pump(tester);
      await tester.tap(_circle(SignInMethod.email));
      await settle(tester);
      expect(nav, ['/auth/login']);
    });

    testWidgets('Nour steps back while the number is typed', (tester) async {
      await _pump(tester);
      const subtitle = 'Sign in to pick up your progress, or carry on without an account.';
      await tester.tap(_number);
      await settle(tester);
      expect(find.text(subtitle), findsNothing);
      expect(
        find.textContaining("Type your number and I'll send a code", findRichText: true),
        findsOne,
      );
      // A tap anywhere else closes the keypad, which has no key for it.
      await tester.tapAt(const Offset(20, 300));
      await settle(tester);
      expect(find.text(subtitle), findsOne);
    });
  });

  group('with phone sign-in off', () {
    testWidgets('email leads, and Google and Apple are the circles', (tester) async {
      await _pump(tester, phone: false);
      expect(find.text('Mobile number'), findsNothing);
      expect(tester.widget<LammaButton>(_button(_email)).kind, LammaButtonKind.primary);
      expect(_circle(SignInMethod.google), findsOne);
      expect(_circle(SignInMethod.apple), findsOne);
      expect(_circle(SignInMethod.email), findsNothing);
      expect(_top(tester, _button(_email)), lessThan(_top(tester, _circle(SignInMethod.google))));
    });

    testWidgets('with neither Google nor Apple there is no row of circles', (tester) async {
      await _pump(tester, phone: false, social: false);
      expect(find.byType(SignInCircle), findsNothing);
      expect(find.text('or continue with'), findsNothing);
      expect(_button(_email), findsOne);
    });

    testWidgets('email opens log-in for someone signed out', (tester) async {
      final (nav, _) = await _pump(tester, phone: false);
      await tester.tap(_button(_email));
      await settle(tester);
      expect(nav, ['/auth/login']);
    });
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
    testWidgets('is told a new number keeps their progress, and email makes an account', (
      tester,
    ) async {
      final (nav, _) = await _pump(tester, state: guestAuth(), upgrade: true);
      expect(find.text('Save your progress'), findsOneWidget);
      expect(_button(_guest), findsNothing);
      expect(find.text("A new number keeps everything you've earned as a guest."), findsOne);
      await tester.tap(_circle(SignInMethod.email));
      await settle(tester);
      expect(nav, ['/auth/register?upgrade=1']);
    });

    testWidgets('the code screen keeps them in the sign-in flow', (tester) async {
      final (nav, _) = await _pump(tester, state: guestAuth(), upgrade: true);
      await _sendNumber(tester, '01001234567');
      expect(nav, ['/auth/phone?phone=%2B201001234567&wait=60&channel=sms&upgrade=1']);
    });

    testWidgets('without phone sign-in, email leads with its own note', (tester) async {
      await _pump(tester, state: guestAuth(), upgrade: true, phone: false);
      expect(
        find.text("Creating an account keeps everything you've earned as a guest."),
        findsOneWidget,
      );
    });

    testWidgets('Google signs them in', (tester) async {
      final (_, auth) = await _pump(tester, state: guestAuth(), upgrade: true);
      await tester.tap(_circle(SignInMethod.google));
      await settle(tester);
      expect(auth.calls, ['google']);
      expect(auth.state.isGuest, isFalse);
    });
  });

  testWidgets('closing the Google sheet is not an error', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.script.socialSucceeds = false;
    await tester.tap(_circle(SignInMethod.google));
    await settle(tester);
    expect(auth.calls, ['google']);
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text("Yesss! Let's go 🚀"), findsNothing);
  });

  testWidgets('an Android Google sheet that ends without an account is said, not cheered', (
    tester,
  ) async {
    final (_, auth) = await _pump(tester);
    auth.script.fail = const GoogleSignInUnfinished('[16] Account reauth failed.');
    await tester.tap(_circle(SignInMethod.google));
    await settle(tester);
    expect(
      find.text("Google sign-in didn't finish. Try again, or use another way to sign in."),
      findsOneWidget,
    );
    expect(find.text("Yesss! Let's go 🚀"), findsNothing);
  });

  testWidgets('a failure is said, and the buttons work again', (tester) async {
    final (_, auth) = await _pump(tester);
    auth.script.fail = const ApiNetworkError();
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
    for (final scale in [1.0, 1.3]) {
      testWidgets('with the keypad up, the number and Send code both show above it '
          '(${locale.languageCode}, text ×$scale)', (tester) async {
        await _pump(tester, locale: locale, upgrade: true);
        tester.view.physicalSize = const Size(390 * 3, 844 * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(tester);
        await tester.tap(_number);
        await settle(tester);
        const keypad = 300.0;
        tester.view.viewInsets = const FakeViewPadding(bottom: keypad * 3);
        addTearDown(tester.view.resetViewInsets);
        await settle(tester);
        final send = find.descendant(
          of: find.byType(PhoneSignInForm),
          matching: find.byType(LammaButton),
        );
        expect(tester.getBottomLeft(send).dy, lessThanOrEqualTo(844 - keypad));
        expect(tester.getTopLeft(_number).dy, greaterThan(0));
      });
    }
    for (final phone in [true, false]) {
      testWidgets('every way in fits a short phone at a large text size '
          '(${locale.languageCode}, phone ${phone ? 'on' : 'off'})', (tester) async {
        await _pump(tester, locale: locale, phone: phone);
        tester.view.physicalSize = const Size(360 * 3, 640 * 3);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await settle(tester);
        expect(tester.takeException(), isNull);
        // Too tall for the screen, so it scrolls instead of overflowing.
        await tester.scrollUntilVisible(
          _button(locale == en ? _guest : 'كمّل من غير حساب'),
          100,
          scrollable: find.byType(Scrollable).first,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
