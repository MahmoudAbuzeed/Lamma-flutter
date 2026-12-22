import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/home/presentation/widgets/home_widgets.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

String _today() {
  final n = DateTime.now().toUtc();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}-${two(n.month)}-${two(n.day)}';
}

void main() {
  testWidgets('the first look of the day is sealed; opening it is remembered', (tester) async {
    await pumpScreen(
      tester,
      MotionScope(
        scale: MotionScale.full,
        child: DailyDoseReveal(daily: dailyFixture, openAfter: const Duration(seconds: 30)),
      ),
    );
    expect(find.text("Today's dose is ready"), findsOneWidget);
    expect(find.text('Today in history'), findsNothing);
    await tester.tap(find.text("Today's dose is ready"));
    await settle(tester);
    expect(find.text('Today in history'), findsOneWidget);
    expect(find.text("Today's dose is ready"), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('daily_seen_date'), _today());
  });

  testWidgets('opened today and then played, the dose folds down from its pane', (tester) async {
    final daily = ValueNotifier(dailyFixture);
    addTearDown(daily.dispose);
    await pumpScreen(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: ValueListenableBuilder(
          valueListenable: daily,
          builder: (context, value, _) =>
              DailyDoseReveal(daily: value, openAfter: const Duration(seconds: 30)),
        ),
      ),
      motion: MotionScale.full,
    );
    await tester.tap(find.text("Today's dose is ready"));
    await settle(tester);
    final dose = find.byType(DailyDoseHero);
    final tall = tester.getSize(dose).height;

    // The turned card is left behind for the row; the dose itself is the one that was there.
    daily.value = dailyFixture.copyWith(played: const {'score': 400, 'correct': 4, 'total': 6});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.byType(FlipCard), findsNothing);
    expect(find.text('4 of 6 correct'), findsOneWidget);
    expect(tester.getSize(dose).height, allOf(lessThan(tall), greaterThan(96)));
    await settle(tester);
    expect(tester.getSize(dose).height, lessThan(96));
  });

  testWidgets('seen today, already played, or reduced motion: face-up at once', (tester) async {
    await pumpScreen(
      tester,
      MotionScope(
        scale: MotionScale.full,
        child: DailyDoseReveal(daily: dailyFixture),
      ),
      prefs: {'daily_seen_date': _today()},
    );
    expect(find.byType(FlipCard), findsNothing);
    expect(find.text('Today in history'), findsOneWidget);

    await pumpScreen(
      tester,
      MotionScope(
        scale: MotionScale.full,
        child: DailyDoseReveal(daily: dailyFixture.copyWith(played: const {'score': 10})),
      ),
    );
    expect(find.byType(FlipCard), findsNothing);

    await pumpScreen(tester, DailyDoseReveal(daily: dailyFixture));
    expect(find.byType(FlipCard), findsNothing);
    expect(find.text('Today in history'), findsOneWidget);
  });
}
