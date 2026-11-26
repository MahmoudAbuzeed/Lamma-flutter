import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/features/onboarding/presentation/onboarding_screen.dart';
import 'package:lamma/shared/widgets/look_picker.dart';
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

/// Skips the slides, ticks the age box and taps the last button.
Future<void> _finish(WidgetTester tester) async {
  await _toAgeGate(tester);
  await tester.tap(find.text('I confirm I am 13 or older'));
  await settle(tester);
  await tester.tap(find.text("Let's go"));
  await settle(tester);
}

Future<(NavLog, RecordingAuth)> _pump(
  WidgetTester tester, {
  Exception? fail,
  bool guestPlay = true,
}) async {
  final auth = RecordingAuth(const SignedOut())..fail = fail;
  final nav = await pumpScreen(
    tester,
    const OnboardingScreen(),
    authController: () => auth,
    overrides: [flagProvider(FlagKeys.guestPlay).overrideWithValue(guestPlay)],
  );
  return (nav, auth);
}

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

    expect(auth.calls, ['guest']);
    final container = ProviderScope.containerOf(tester.element(find.byType(OnboardingScreen)));
    expect(container.read(authControllerProvider).isGuest, isTrue);
    // The router takes it from here (auth_redirect_test); this screen sends nobody to /auth.
    expect(nav, isEmpty);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarding_done'), isTrue);
    expect(prefs.getBool('age_confirmed'), isTrue);
  });

  testWidgets('the age box comes first: the button does nothing until it is ticked', (
    tester,
  ) async {
    final (nav, auth) = await _pump(tester);
    await _toAgeGate(tester);
    await tester.tap(find.text("Let's go"));
    await settle(tester);
    expect(auth.calls, isEmpty);
    expect(nav, isEmpty);
  });

  testWidgets('with no network the welcome screen takes over and says why', (tester) async {
    final (nav, auth) = await _pump(tester, fail: const ApiNetworkError());
    await _finish(tester);
    expect(auth.calls, ['guest']);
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
