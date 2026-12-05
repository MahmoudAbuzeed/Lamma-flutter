import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/auth/auth_state.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/onboarding/presentation/onboarding_screen.dart';
import 'package:lamma/features/onboarding/presentation/widgets/language_pill.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/recording_auth.dart';

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

/// The intro in the language saved in prefs ([saved]), or the test device's (English).
Future<void> _pump(WidgetTester tester, {String? saved}) => pumpScreen(
  tester,
  const OnboardingScreen(),
  authController: () => RecordingAuth(const SignedOut()),
  followLocale: true,
  prefs: {'locale': ?saved},
  overrides: [
    soundEnabledProvider.overrideWith(_SoundOff.new),
    flagProvider(FlagKeys.guestPlay).overrideWithValue(true),
  ],
);

Finder _nour(String words) => find.textContaining(words, findRichText: true);

final _pill = find.byType(LanguagePill);
final _sheet = find.byType(LanguagePickerSheet);

void main() {
  testWidgets('the pill names the language on screen and switches the intro at once', (
    tester,
  ) async {
    await _pump(tester, saved: 'ar-EG');
    expect(find.descendant(of: _pill, matching: find.text('عربي مصري')), findsOneWidget);
    expect(find.text('عدّي'), findsOneWidget);
    expect(_nour('عشر طرق للعب'), findsOneWidget);

    await tester.tap(_pill);
    await settle(tester);
    // Each language under its own name, the one on screen ticked.
    for (final name in ['عربي مصري', 'عربي فصحى', 'English']) {
      expect(find.descendant(of: _sheet, matching: find.text(name)), findsOneWidget);
    }
    final tick = find.descendant(of: _sheet, matching: find.byIcon(LammaIcons.check));
    expect(tick, findsOneWidget);
    expect(
      tester.getCenter(tick).dy,
      moreOrLessEquals(
        tester.getCenter(find.descendant(of: _sheet, matching: find.text('عربي مصري'))).dy,
        epsilon: 1,
      ),
    );

    await tester.tap(find.descendant(of: _sheet, matching: find.text('English')));
    await settle(tester);
    expect(_sheet, findsNothing);
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Play in 10 formats'), findsOneWidget);
    // Nour says her line again, in the new language.
    expect(_nour('Ten ways to play'), findsOneWidget);
    expect(find.bySemanticsLabel('Language: English'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), 'en');
  });

  testWidgets('closing the sheet keeps the language', (tester) async {
    await _pump(tester);
    await tester.tap(_pill);
    await settle(tester);
    await tester.tapAt(const Offset(195, 40));
    await settle(tester);
    expect(_sheet, findsNothing);
    expect(find.text('Skip'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), isNull);
  });

  testWidgets('the pill stays on the last page, and a switch there keeps the name', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('Skip'));
    await settle(tester);
    await tester.tap(find.text('Next'));
    await settle(tester);
    expect(find.text('Skip'), findsNothing);
    expect(_pill, findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Mona');
    await settle(tester);

    await tester.tap(_pill);
    await settle(tester);
    await tester.tap(find.descendant(of: _sheet, matching: find.text('عربي فصحى')));
    await settle(tester);
    expect(find.text('هيا نبدأ'), findsOneWidget);
    expect(find.descendant(of: _pill, matching: find.text('عربية فصحى')), findsOneWidget);
    expect(find.text('Mona'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('locale'), 'ar');
  });
}
