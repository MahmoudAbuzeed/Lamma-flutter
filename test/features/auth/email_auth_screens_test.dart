import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/features/auth/presentation/email_auth_screens.dart';
import 'package:lamma/features/auth/presentation/otp_screen.dart';
import 'package:lamma/features/auth/presentation/widgets/auth_tab_toggle.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester,
  Widget screen, {
  AuthState state = const SignedOut(),
  bool upgrade = false,
  Locale locale = en,
}) async {
  final auth = RecordingAuth(state);
  final nav = await pumpScreen(
    tester,
    screen,
    authController: () => auth,
    locale: locale,
    location: upgrade ? '/?upgrade=1' : '/',
    overrides: [soundEnabledProvider.overrideWith(_SoundOff.new)],
  );
  return (nav, auth);
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

/// A side of the log-in / create-account toggle.
Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(AuthTabToggle), matching: find.text(label)));
  await settle(tester);
}

Finder _input(String label) => find.descendant(
  of: find.widgetWithText(LammaTextField, label),
  matching: find.byType(EditableText),
);

Future<void> _type(WidgetTester tester, String label, String text) async {
  await tester.enterText(_input(label), text);
  await tester.pump();
}

/// Seconds left before "Resend code" can be tapped; 0 once it can.
int _resendLeft(WidgetTester tester) {
  final label = tester.widget<Text>(find.textContaining('Resend code')).data!;
  return int.parse(RegExp(r'\((\d+)\)').firstMatch(label)?.group(1) ?? '0');
}

Future<void> _press(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(LammaButton, label));
  await settle(tester);
}

ApiHttpError _taken() => ApiHttpError(
  ErrorEnvelope.fromJson(const {
    'code': 'EMAIL_ALREADY_REGISTERED',
    'message': 'taken',
  }, fallbackStatus: 409),
);

const _mona = 'mona@test.local';
const _monaQ = 'mona%40test.local';

void main() {
  group('log in', () {
    testWidgets('says what is missing instead of only turning red, and sends nothing', (
      tester,
    ) async {
      final (_, auth) = await _pump(tester, const EmailAuthScreen());
      await _press(tester, 'Log in');
      expect(find.text('This is required.'), findsNWidgets(2));
      await _type(tester, 'Email', 'mona@');
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('is quiet until the first try', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      await _type(tester, 'Email', 'mo');
      expect(find.text('Enter a valid email address.'), findsNothing);
    });

    testWidgets('logs in with the trimmed email; an old short password is the server call', (
      tester,
    ) async {
      final (_, auth) = await _pump(tester, const EmailAuthScreen());
      await _type(tester, 'Email', '  $_mona ');
      await _type(tester, 'Password', 'old');
      await _press(tester, 'Log in');
      expect(auth.calls, ['login $_mona']);
    });

    testWidgets('the password can be shown and hidden again', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      bool hidden() => tester.widget<EditableText>(_input('Password')).obscureText;
      expect(hidden(), isTrue);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(hidden(), isFalse);
      await tester.tap(find.byTooltip('Hide password'));
      await tester.pump();
      expect(hidden(), isTrue);
    });

    testWidgets('the typed email goes along to sign-up and to the forgotten password', (
      tester,
    ) async {
      final (nav, _) = await _pump(tester, const EmailAuthScreen());
      await _type(tester, 'Email', _mona);
      await tester.tap(find.text('Forgot your password?'));
      await settle(tester);
      expect(nav, ['/auth/forgot?email=$_monaQ']);
    });

    testWidgets('"Create account" turns the form over and keeps the email', (tester) async {
      final (nav, _) = await _pump(tester, const EmailAuthScreen());
      await _type(tester, 'Email', _mona);
      await _tab(tester, 'Create account');
      expect(find.widgetWithText(LammaTextField, 'Your name'), findsOneWidget);
      expect(tester.widget<EditableText>(_input('Email')).controller.text, _mona);
      await _tab(tester, 'Log in');
      expect(find.widgetWithText(LammaTextField, 'Your name'), findsNothing);
      expect(tester.widget<EditableText>(_input('Email')).controller.text, _mona);
      expect(nav, isEmpty);
    });

    testWidgets('arrives with the email filled in', (tester) async {
      await _pump(tester, const EmailAuthScreen(initialEmail: _mona));
      expect(tester.widget<EditableText>(_input('Email')).controller.text, _mona);
    });

    testWidgets('tells a guest that logging in leaves the guest behind', (tester) async {
      const note =
          'Logging in opens that account. What you did as a guest stays behind on this device.';
      final (nav, _) = await _pump(
        tester,
        const EmailAuthScreen(),
        state: guestAuth(),
        upgrade: true,
      );
      expect(find.text(note), findsOneWidget);
      await _tab(tester, 'Create account');
      expect(find.text(note), findsNothing);
      expect(find.text('Your guest progress moves into the new account.'), findsOneWidget);
      expect(nav, isEmpty);
    });

    testWidgets('says nothing of the kind to someone signed out', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      expect(find.textContaining('as a guest'), findsNothing);
    });

    testWidgets('an unverified email goes to the code screen', (tester) async {
      final auth = _Unverified();
      final nav = await pumpScreen(tester, const EmailAuthScreen(), authController: () => auth);
      await _type(tester, 'Email', _mona);
      await _type(tester, 'Password', 'Passw0rd!');
      await _press(tester, 'Log in');
      expect(nav, ['/auth/otp?email=$_monaQ']);
    });
  });

  group('create account', () {
    Future<void> fill(WidgetTester tester, {String password = 'Passw0rd!'}) async {
      await _type(tester, 'Your name', 'Mona');
      await _type(tester, 'Email', _mona);
      await _type(tester, 'Password', password);
    }

    testWidgets('shows the password rule up front and each unmet part of it', (tester) async {
      final (_, auth) = await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      for (final rule in ['8+ characters', 'A letter (a-z)', 'A number (0-9)']) {
        expect(find.text(rule), findsOneWidget);
      }
      await fill(tester, password: 'abc12');
      await _press(tester, 'Create account');
      expect(find.text('Use at least 8 characters.'), findsOneWidget);
      await _type(tester, 'Password', '12345678');
      expect(find.text('Add a letter (a-z).'), findsOneWidget);
      await _type(tester, 'Password', 'abcdefgh');
      expect(find.text('Add a number (0-9).'), findsOneWidget);
      await _type(tester, 'Your name', 'M');
      expect(find.text('Use at least 2 characters.'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('someone signed out registers, then enters the code', (tester) async {
      final (nav, auth) = await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      await fill(tester);
      await _press(tester, 'Create account');
      expect(auth.calls, ['register Mona $_mona']);
      expect(nav, ['/auth/otp?email=$_monaQ']);
    });

    testWidgets('a guest keeps their account: the sign-up claims it', (tester) async {
      final (nav, auth) = await _pump(
        tester,
        const EmailAuthScreen(initialTab: AuthTab.register),
        state: guestAuth(),
        upgrade: true,
      );
      expect(find.text('Your guest progress moves into the new account.'), findsOneWidget);
      await fill(tester);
      await _press(tester, 'Create account');
      expect(auth.calls, ['upgrade Mona $_mona']);
      expect(nav, ['/auth/otp?claim=1&email=$_monaQ&upgrade=1']);
    });

    testWidgets('an email that has an account offers logging in with it', (tester) async {
      final (nav, auth) = await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      auth.script.fail = _taken();
      await fill(tester);
      await _press(tester, 'Create account');
      expect(find.text('This email already has an account.'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, 'Log in instead'));
      await settle(tester);
      expect(find.widgetWithText(LammaButton, 'Log in'), findsOneWidget);
      expect(tester.widget<EditableText>(_input('Email')).controller.text, _mona);
      expect(nav, isEmpty);
    });

    testWidgets('the offer goes away once the email is changed', (tester) async {
      final (_, auth) = await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      auth.script.fail = _taken();
      await fill(tester);
      await _press(tester, 'Create account');
      await _type(tester, 'Email', 'other@test.local');
      expect(find.text('This email already has an account.'), findsNothing);
      await _press(tester, 'Create account');
      expect(auth.calls.last, 'register Mona other@test.local');
    });

    testWidgets('other failures are said in a message', (tester) async {
      final (_, auth) = await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      auth.script.fail = const ApiNetworkError();
      await fill(tester);
      await _press(tester, 'Create account');
      expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
    });
  });

  group('the code', () {
    Future<void> enter(WidgetTester tester, String code) async {
      await tester.enterText(find.byType(EditableText), code);
      await settle(tester);
    }

    testWidgets('a sign-up code verifies the email', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      await enter(tester, '123456');
      expect(auth.calls, ['verify $_mona 123456']);
    });

    testWidgets('a code typed on an Arabic keyboard is sent as 0-9', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      await enter(tester, '١٢٣٤٥٦');
      expect(auth.calls, ['verify $_mona 123456']);
    });

    testWidgets('anything that is not a digit stays out of the cells', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      await enter(tester, '12 a۳-٤');
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, '1234');
      expect(auth.calls, isEmpty);
    });

    testWidgets("a guest's code turns the guest into the account", (tester) async {
      final (_, auth) = await _pump(
        tester,
        const OtpScreen(email: _mona, guestUpgrade: true),
        state: guestAuth(),
        upgrade: true,
      );
      expect(find.text('We sent a 6-digit code to $_mona.'), findsOneWidget);
      await enter(tester, '654321');
      expect(auth.calls, ['confirm 654321']);
      expect(auth.state.isGuest, isFalse);
    });

    testWidgets("a guest's resend asks for the guest's own new code", (tester) async {
      final (_, auth) = await _pump(
        tester,
        const OtpScreen(email: _mona, guestUpgrade: true),
        state: guestAuth(),
        upgrade: true,
      );
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(auth.calls, ['resendUpgrade']);
    });

    testWidgets('resend waits out the minute the server allows, then mails a new code', (
      tester,
    ) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      expect(
        find.text('Codes can take a minute to arrive. Not there? Check Spam or Junk.'),
        findsOne,
      );
      final left = _resendLeft(tester);
      expect(left, inInclusiveRange(55, 60));
      await tester.pump(Duration(seconds: left - 1));
      expect(_resendLeft(tester), 1);
      await tester.tap(find.textContaining('Resend code'));
      await tester.pump();
      expect(auth.calls, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(auth.calls, ['resend $_mona']);
      expect(find.text('A new code is on its way'), findsOneWidget);
      expect(_resendLeft(tester), inInclusiveRange(55, 60));
    });

    testWidgets('a resend the server refuses as too soon starts the wait again', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      await tester.pump(const Duration(seconds: 61));
      auth.script.fail = ApiHttpError(
        ErrorEnvelope.fromJson(const {'code': 'RATE_LIMITED'}, fallbackStatus: 429),
      );
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(auth.calls, ['resend $_mona']);
      expect(find.text('Slow down a little and try again.'), findsOneWidget);
      expect(_resendLeft(tester), inInclusiveRange(55, 60));
    });

    testWidgets('a resend that fails for another reason can be tried again at once', (
      tester,
    ) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      await tester.pump(const Duration(seconds: 61));
      auth.script.fail = const ApiNetworkError();
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(auth.calls, ['resend $_mona', 'resend $_mona']);
    });

    testWidgets('a wrong code is said and the cells empty for another try', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      auth.script.fail = ApiHttpError(
        ErrorEnvelope.fromJson(const {
          'code': 'OTP_INVALID',
          'message': 'That code is not right.',
        }, fallbackStatus: 400),
      );
      await enter(tester, '000000');
      expect(find.text('That code is not right.'), findsOneWidget);
      expect(tester.widget<EditableText>(find.byType(EditableText)).controller.text, isEmpty);
    });

    /// Puts [text] on the clipboard the way the platform would answer for it.
    void clipboardHolds(WidgetTester tester, String? text) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
        call,
      ) async {
        if (call.method == 'Clipboard.getData') return text == null ? null : {'text': text};
        return null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
    }

    for (final (label, copied) in [
      ('just the code', '494120'),
      (
        'a whole line of the Arabic mail',
        'كود التفعيل بتاعك في لمّة هو: ٤٩٤١٢٠. صالح لمدة ١٠ دقايق.',
      ),
      ('a spaced-out code', '494 120'),
    ]) {
      testWidgets('Paste code fills every cell from $label and sends it', (tester) async {
        final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
        clipboardHolds(tester, copied);
        await tester.tap(find.text('Paste code'));
        await settle(tester);
        expect(auth.calls, ['verify $_mona 494120']);
      });
    }

    testWidgets('Paste code with nothing copied says how to get the code', (tester) async {
      final (_, auth) = await _pump(tester, const OtpScreen(email: _mona));
      clipboardHolds(tester, 'see you at 9');
      await tester.tap(find.text('Paste code'));
      await settle(tester);
      expect(auth.calls, isEmpty);
      expect(find.text('No code copied yet. Copy it from the email first.'), findsOneWidget);
    });
  });

  group('forgotten password', () {
    testWidgets('needs an address, then moves on to the code with it', (tester) async {
      final (nav, auth) = await _pump(tester, const ForgotPasswordScreen());
      await _press(tester, 'Send code');
      expect(find.text('This is required.'), findsOneWidget);
      expect(auth.calls, isEmpty);
      await _type(tester, 'Email', _mona);
      await _press(tester, 'Send code');
      expect(auth.calls, ['forgot $_mona']);
      expect(nav, ['/auth/reset?email=$_monaQ']);
    });

    testWidgets('a new password meets the same rule as a first one', (tester) async {
      final (nav, auth) = await _pump(tester, const ResetPasswordScreen(email: _mona));
      await _press(tester, 'Save');
      expect(find.text('This is required.'), findsNWidgets(2));
      await _type(tester, 'Code', '123');
      expect(find.text('Enter the 6-digit code.'), findsOneWidget);
      await _type(tester, 'Code', '123456');
      await _type(tester, 'New password', 'abcdefgh');
      expect(find.text('Add a number (0-9).'), findsOneWidget);
      expect(auth.calls, isEmpty);
      await _type(tester, 'New password', 'Passw0rd!');
      await _press(tester, 'Save');
      expect(auth.calls, ['reset $_mona 123456']);
      expect(nav, ['/auth/login?email=$_monaQ']);
    });

    testWidgets('a reset code typed on an Arabic keyboard is sent as 0-9', (tester) async {
      final (_, auth) = await _pump(tester, const ResetPasswordScreen(email: _mona));
      await _type(tester, 'Code', '٦٥٤٣٢١');
      await _type(tester, 'New password', 'Passw0rd!');
      await _press(tester, 'Save');
      expect(auth.calls, ['reset $_mona 654321']);
    });

    testWidgets('a reset code that never came can be asked for again', (tester) async {
      final (_, auth) = await _pump(tester, const ResetPasswordScreen(email: _mona));
      expect(_resendLeft(tester), inInclusiveRange(55, 60));
      await tester.pump(const Duration(seconds: 61));
      await tester.tap(find.text('Resend code'));
      await settle(tester);
      expect(auth.calls, ['forgot $_mona']);
      expect(find.text('A new code is on its way'), findsOneWidget);
    });
  });

  for (final locale in [arEG, en]) {
    for (final (name, screen) in [
      ('log in', const EmailAuthScreen() as Widget),
      ('create account', const EmailAuthScreen(initialTab: AuthTab.register)),
      ('new password', const ResetPasswordScreen(email: _mona)),
    ]) {
      testWidgets('$name shows every message without overflow (${locale.languageCode})', (
        tester,
      ) async {
        await _pump(tester, screen, state: guestAuth(), upgrade: true, locale: locale);
        tester.view.physicalSize = const Size(360 * 3, 2800 * 3);
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.tap(find.byType(LammaButton).first);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }
  }
}

/// A login the server answers with "verify your email first".
class _Unverified extends RecordingAuth {
  _Unverified() : super(const SignedOut());

  @override
  Future<RequiresVerification?> login({required String email, required String password}) async =>
      RequiresVerification(email);
}
