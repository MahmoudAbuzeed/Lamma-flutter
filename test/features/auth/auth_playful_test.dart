import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/auth/presentation/auth_screen.dart';
import 'package:lamma/features/auth/presentation/email_auth_screens.dart';
import 'package:lamma/features/auth/presentation/otp_screen.dart';
import 'package:lamma/features/auth/presentation/widgets/auth_method_switch.dart';
import 'package:lamma/features/auth/presentation/widgets/auth_tab_toggle.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

Future<RecordingAuth> _pump(
  WidgetTester tester,
  Widget screen, {
  Locale locale = en,
  MotionScale motion = MotionScale.off,
  LammaLook look = LammaLook.classic,
}) async {
  final auth = RecordingAuth(const SignedOut(reason: SignOutReason.userAction));
  await pumpScreen(
    tester,
    screen,
    authController: () => auth,
    locale: locale,
    motion: motion,
    look: look,
    overrides: [
      soundEnabledProvider.overrideWith(_SoundOff.new),
      socialSignInProvider.overrideWithValue(FakeSocial(google: true, apple: true)),
      flagProvider(FlagKeys.guestPlay).overrideWithValue(true),
    ],
  );
  return auth;
}

Finder _input(String label) => find.descendant(
  of: find.widgetWithText(LammaTextField, label),
  matching: find.byType(EditableText),
);

/// What Nour is saying: her bubble mixes words and emoji art, so match on the words.
Finder _nour(String words) => find.textContaining(words, findRichText: true);

void main() {
  group('phone sign-in', () {
    testWidgets('shows as coming soon, and a tap only gets a joke from Nour', (tester) async {
      final auth = await _pump(tester, const EmailAuthScreen());
      expect(phoneAuthReady, isFalse);
      expect(find.text('Phone'), findsOneWidget);
      expect(find.text('Coming soon'), findsOneWidget);
      await tester.tap(find.text('Phone'));
      await settle(tester);
      expect(_nour('Phone numbers are coming soon'), findsOneWidget);
      // Still the email form, and nothing was sent.
      expect(find.widgetWithText(LammaTextField, 'Email'), findsOneWidget);
      expect(auth.calls, isEmpty);
    });

    testWidgets('tells a screen reader it is not available yet', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, const EmailAuthScreen());
      expect(
        tester.getSemantics(find.bySemanticsLabel('Phone sign-in, coming soon')),
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
      );
      handle.dispose();
    });
  });

  group('Nour', () {
    testWidgets('greets each side of the toggle', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      expect(_nour('Welcome back, champ!'), findsOneWidget);
      await tester.tap(
        find.descendant(of: find.byType(AuthTabToggle), matching: find.text('Create account')),
      );
      await settle(tester);
      expect(_nour('A new player? Yay!'), findsOneWidget);
    });

    testWidgets('looks away from a hidden password, and notices a shown one', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      await tester.tap(_input('Password'));
      await settle(tester);
      expect(_nour("I'm not looking, promise"), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await settle(tester);
      expect(_nour('Hey, I can see that!'), findsOneWidget);
    });

    testWidgets('says what to fix after a refused try', (tester) async {
      await _pump(tester, const EmailAuthScreen());
      await tester.tap(find.widgetWithText(LammaButton, 'Log in'));
      await settle(tester);
      expect(_nour('A few boxes need a look first'), findsOneWidget);
    });

    testWidgets('greets the player by name once they stop typing it', (tester) async {
      await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
      await tester.enterText(_input('Your name'), 'Mona');
      await settle(tester);
      expect(_nour('Nice to meet you, Mona!'), findsOneWidget);
    });

    testWidgets('tells a joke when tapped', (tester) async {
      await _pump(tester, const AuthScreen());
      expect(_nour('Ready to show off that brain?'), findsOneWidget);
      await tester.tap(find.byType(Mascot));
      await settle(tester);
      expect(_nour('keep an eye on the mouse'), findsOneWidget);
    });
  });

  testWidgets('the password meter ticks each part of the rule and cheers when all are met', (
    tester,
  ) async {
    await _pump(tester, const EmailAuthScreen(initialTab: AuthTab.register));
    Finder ticks() => find.byIcon(LammaIcons.checkCircle);
    expect(ticks(), findsNothing);
    await tester.enterText(_input('Password'), 'abc');
    await settle(tester);
    expect(ticks(), findsOneWidget);
    await tester.enterText(_input('Password'), 'abcdefg1');
    await settle(tester);
    expect(ticks(), findsNWidgets(3));
    expect(_nour('Strong password!'), findsOneWidget);
  });

  // With every decoration running (doodles, wobbling sticker, bouncing title), in both looks
  // and both languages, on a short phone at a large text size.
  for (final look in LammaLook.values) {
    for (final locale in [arEG, en]) {
      for (final (name, screen) in [
        ('welcome', const AuthScreen() as Widget),
        ('log in', const EmailAuthScreen()),
        ('create account', const EmailAuthScreen(initialTab: AuthTab.register)),
        ('forgot password', const ForgotPasswordScreen()),
        ('code', const OtpScreen(email: 'mona@test.local')),
      ]) {
        testWidgets('$name animates without overflow (${look.name}, ${locale.languageCode})', (
          tester,
        ) async {
          tester.platformDispatcher.textScaleFactorTestValue = 1.3;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pump(tester, screen, locale: locale, motion: MotionScale.full, look: look);
          tester.view.physicalSize = const Size(360 * 3, 640 * 3);
          await settle(tester);
          expect(tester.takeException(), isNull);
          expectNoEmojiText(tester);
          // Unmount while the loops run, so a leaked ticker or timer fails here.
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
}
