import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/app_mode/app_mode_controller.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/onboarding/presentation/app_mode_chooser_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';

Finder get _solo => find.byKey(AppModeChooserScreen.soloDoorKey);
Finder get _party => find.byKey(AppModeChooserScreen.partyDoorKey);

ProviderContainer _containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(AppModeChooserScreen)));

void main() {
  testWidgets('two doors of the same weight, and a way back named', (tester) async {
    await pumpScreen(tester, const AppModeChooserScreen());
    expect(find.text('How do you want to play?'), findsOneWidget);
    expect(find.text('Solo'), findsOneWidget);
    expect(find.text('Party'), findsOneWidget);
    expect(find.text('You can switch any time from Home'), findsOneWidget);
    // The one screen with two large panes: a choice between equals.
    expect(find.byType(GlassPane), findsNWidgets(2));
    expect(tester.getSize(_solo), tester.getSize(_party));
    expect(tester.getTopLeft(_solo).dy, lessThan(tester.getTopLeft(_party).dy));
    expectNoEmojiText(tester);
  });

  for (final (door, appMode) in [('solo', AppMode.solo), ('party', AppMode.party)]) {
    testWidgets('the $door door stores the choice and opens Home', (tester) async {
      final nav = await pumpScreen(tester, const AppModeChooserScreen());
      final container = _containerOf(tester);
      final analytics = container.read(analyticsProvider);
      expect(container.read(appModeControllerProvider), isNull);

      await tester.tap(appMode == AppMode.solo ? _solo : _party);
      await settle(tester);

      expect(nav, ['/home']);
      expect(container.read(appModeControllerProvider), appMode);
      expect((await SharedPreferences.getInstance()).getString('app_mode'), appMode.name);
      verify(() => analytics.track('app_mode_chosen', props: {'app_mode': appMode.name})).called(1);
    });
  }

  testWidgets('each door is one button that says where it leads', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpScreen(tester, const AppModeChooserScreen());
    expect(
      tester.getSemantics(_solo),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: "Solo. Today's dose, your streak and quizzes at your own pace",
      ),
    );
    expect(
      tester.getSemantics(_party),
      isSemantics(
        isButton: true,
        hasTapAction: true,
        label: 'Party. Rooms, voice and 1v1 showdowns',
      ),
    );
    handle.dispose();
  });

  testWidgets('reads right to left in Egyptian Arabic', (tester) async {
    await pumpScreen(tester, const AppModeChooserScreen(), locale: arEG);
    expect(tester.takeException(), isNull);
    expect(find.text('تحب تلعب إزاي؟'), findsOneWidget);
    expect(find.text('لوحدك'), findsOneWidget);
    expect(find.text('لمّة'), findsOneWidget);
    // Art leads from the right, the caret closes on the left.
    final art = tester.getCenter(find.descendant(of: _solo, matching: find.byType(LammaEmoji)));
    final caret = tester.getCenter(find.descendant(of: _solo, matching: find.byType(Icon)));
    expect(art.dx, greaterThan(caret.dx));
    expectNoEmojiText(tester);
  });

  for (final locale in [en, arEG]) {
    testWidgets('a short phone at a large text size scrolls instead of overflowing '
        '(${locale.languageCode})', (tester) async {
      await pumpScreen(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.4)),
            child: const AppModeChooserScreen(),
          ),
        ),
        locale: locale,
      );
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      await settle(tester);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(_party);
      await settle(tester);
      await tester.tap(_party);
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect((await SharedPreferences.getInstance()).getString('app_mode'), 'party');
    });
  }
}
