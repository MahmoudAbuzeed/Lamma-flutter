import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/features/onboarding/presentation/onboarding_screen.dart';
import 'package:lamma/features/onboarding/presentation/widgets/intro_art_strip.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

/// Skips the slides and moves past the style choice to the age gate.
Future<void> _toAgeGate(WidgetTester tester) async {
  await tester.tap(find.text('Skip'));
  await settle(tester);
  await tester.tap(find.text('Next'));
  await settle(tester);
}

/// Skips the slides, writes a name, ticks the age box and taps the last button.
Future<void> _finish(WidgetTester tester) async {
  await _toAgeGate(tester);
  await tester.enterText(find.byType(TextFormField), 'Mona');
  await settle(tester);
  await tester.tap(find.text('I confirm I am 13 or older'));
  await settle(tester);
  await tester.tap(find.text("Let's go"));
  await settle(tester);
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester, {
  Exception? fail,
  bool guestPlay = true,
  Locale locale = en,
  MotionScale motion = MotionScale.off,
  LammaLook look = LammaLook.classic,
}) async {
  final auth = RecordingAuth(const SignedOut())..script.fail = fail;
  final nav = await pumpScreen(
    tester,
    const OnboardingScreen(),
    authController: () => auth,
    locale: locale,
    motion: motion,
    look: look,
    overrides: [
      soundEnabledProvider.overrideWith(_SoundOff.new),
      flagProvider(FlagKeys.guestPlay).overrideWithValue(guestPlay),
    ],
  );
  return (nav, auth);
}

/// The first art tile of the slide on screen (the doodles behind are emoji art too).
final _tile = find
    .descendant(of: find.byType(IntroArtStrip), matching: find.byType(LammaEmoji))
    .first;

/// What Nour is saying: her bubble mixes words and emoji art, so match on the words.
Finder _nour(String words) => find.textContaining(words, findRichText: true);

void main() {
  testWidgets('skipping the slides stops at the style choice, and a pick applies at once', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Skip'));
    await settle(tester);
    expect(find.text('Pick your style'), findsOneWidget);
    expect(find.byType(LookChoiceCard), findsNWidgets(2));
    final container = ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)));
    expect(container.read(themeLookControllerProvider), LammaLook.classic);

    await tester.tap(find.text('Blossom'));
    await settle(tester);
    expect(container.read(themeLookControllerProvider), LammaLook.blossom);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_look'), 'blossom');

    // Skip is still there and goes on to the age gate.
    await tester.tap(find.text('Skip'));
    await settle(tester);
    expect(find.text('I confirm I am 13 or older'), findsOneWidget);
  });

  testWidgets('the last step makes a guest and shows no sign-in screen', (tester) async {
    final (nav, auth) = await _pump(tester);
    await _finish(tester);

    expect(auth.calls, ['guest Mona']);
    final container = ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)));
    expect(container.read(authControllerProvider).isGuest, isTrue);
    // The router takes it from here (auth_redirect_test); this screen sends nobody to /auth.
    expect(nav, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarding_done'), isTrue);
    expect(prefs.getBool('age_confirmed'), isTrue);
  });

  testWidgets('a name and the age box come first: the button does nothing until both', (
    tester,
  ) async {
    final (nav, auth) = await _pump(tester);
    await _toAgeGate(tester);
    expect(_nour("I'm 3"), findsOneWidget);
    await tester.tap(find.text('I confirm I am 13 or older'));
    await settle(tester);
    await tester.tap(find.text("Let's go"));
    await settle(tester);
    expect(auth.calls, isEmpty);
    expect(nav, isEmpty);
    // Nour asks for the name, which the others will see.
    expect(_nour("What's your name?"), findsWidgets);
    await tester.enterText(find.byType(TextFormField), 'M');
    await settle(tester);
    await tester.tap(find.text("Let's go"));
    await settle(tester);
    expect(auth.calls, isEmpty, reason: 'one letter is not a name');
    await tester.enterText(find.byType(TextFormField), 'Mona');
    await settle(tester);
    await tester.tap(find.text('I confirm I am 13 or older'));
    await settle(tester);
    await tester.tap(find.text("Let's go"));
    await settle(tester);
    expect(auth.calls, isEmpty);
    // With a name, Nour points at the box instead.
    expect(_nour('Tick the box first'), findsOneWidget);

    await tester.tap(find.text('I confirm I am 13 or older'));
    await settle(tester);
    expect(_nour('Welcome to the club'), findsOneWidget);
  });

  testWidgets('Nour greets every page with its own line', (tester) async {
    await _pump(tester);
    expect(_nour('Ten ways to play'), findsOneWidget);
    for (final line in ['Bring your friends', 'Best Cat', 'Pick a style', "I'm 3"]) {
      await tester.tap(find.text('Next'));
      await settle(tester);
      expect(_nour(line), findsOneWidget, reason: line);
    }
  });

  testWidgets('Skip gets a sulk from Nour, and each style a reaction', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Skip'));
    await settle(tester);
    expect(_nour('Skipping my speech'), findsOneWidget);
    // Skip runs past the second and third slides without Nour reading their lines out.
    expect(_nour('Bring your friends'), findsNothing);

    await tester.tap(find.text('Blossom'));
    await settle(tester);
    expect(_nour('I feel like a star'), findsOneWidget);
    await tester.tap(find.text('Classic'));
    await settle(tester);
    expect(_nour('The genius pick'), findsOneWidget);
  });

  testWidgets('tapping Nour tells a joke, and a tile can be tapped', (tester) async {
    await _pump(tester);
    await tester.tap(find.byType(Mascot));
    await settle(tester);
    expect(_nour('keep an eye on the mouse'), findsOneWidget);

    await tester.tap(_tile);
    await settle(tester);
    expect(tester.takeException(), isNull);
  });

  for (final look in LammaLook.values) {
    for (final locale in [arEG, en]) {
      testWidgets('plays through with full motion on a short phone (${look.name}, '
          '${locale.languageCode})', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final (_, auth) = await _pump(tester, locale: locale, motion: MotionScale.full, look: look);
        tester.view.physicalSize = const Size(360 * 3, 640 * 3);
        await settle(tester);
        expect(find.byType(IntroArtStrip), findsOneWidget);
        await tester.tap(find.byType(Mascot));
        await tester.tap(_tile);
        await settle(tester);
        final next = find.byType(LammaButton);
        for (var i = 0; i < 4; i++) {
          await tester.tap(next);
          await settle(tester);
          expect(tester.takeException(), isNull);
          expectNoEmojiText(tester);
        }
        // A swipe back and forth, against and with the reading direction.
        final ltr = locale.languageCode != 'ar';
        await tester.fling(find.byType(PageView), Offset(ltr ? 300 : -300, 0), 1000);
        await settle(tester);
        expect(find.byType(LookChoiceCard), findsNWidgets(2));
        await tester.fling(find.byType(PageView), Offset(ltr ? -300 : 300, 0), 1000);
        await settle(tester);
        final ageBox = find.descendant(of: find.byType(Shake), matching: find.byType(GlowCard));
        expect(ageBox, findsOneWidget);
        // The locked button brings the name, then the box, into view (this short page
        // scrolls) with Nour's hint; a name and a tick open the button and the party starts.
        await tester.tap(next);
        await settle(tester);
        await tester.enterText(find.byType(TextFormField), 'Mona');
        await settle(tester);
        await tester.tap(next);
        await settle(tester);
        await tester.ensureVisible(ageBox);
        await tester.tap(ageBox);
        await settle(tester);
        await tester.tap(next);
        await settle(tester);
        expect(auth.calls, ['guest Mona']);
        expect(tester.takeException(), isNull);
        // Unmount while the loops run, so a leaked ticker or timer fails here.
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('with no network the welcome screen takes over and says why', (tester) async {
    final (nav, auth) = await _pump(tester, fail: const ApiNetworkError());
    await _finish(tester);
    expect(auth.calls, ['guest Mona']);
    expect(nav, ['/auth']);
    expect(find.text("You're offline. Check your connection and try again."), findsOneWidget);
  });

  testWidgets('with guests switched off it goes to the welcome screen without trying', (
    tester,
  ) async {
    final (nav, auth) = await _pump(tester, guestPlay: false);
    await _finish(tester);
    expect(auth.calls, isEmpty);
    expect(nav, ['/auth']);
    expect(find.byType(SnackBar), findsNothing);
  });
}
