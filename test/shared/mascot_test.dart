import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

// One theme instance: a fresh ThemeData per pump would make AnimatedTheme tick for 200 ms
// and the ticker assertions would count it.
final _theme = buildLammaTheme(Brightness.light);

Widget _host(MotionScale scale, Widget child) => MaterialApp(
  theme: _theme,
  home: MotionScope(
    scale: scale,
    child: Center(child: child),
  ),
);

void main() {
  testWidgets('every mood and costume paints, and a static Nour owns no tickers', (tester) async {
    for (final mood in MascotMood.values) {
      for (final costume in MascotCostume.values) {
        await tester.pumpWidget(
          _host(MotionScale.full, Mascot(size: 64, mood: mood, costume: costume, animate: false)),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: '$mood / $costume');
        expect(tester.binding.transientCallbackCount, 0, reason: '$mood / $costume');
      }
    }
  });

  testWidgets('an animated Nour ticks, and stops when told', (tester) async {
    await tester.pumpWidget(_host(MotionScale.full, const Mascot(size: 64)));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pumpWidget(_host(MotionScale.full, const Mascot(size: 64, animate: false)));
    await tester.pump();
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a reaction shows for its hold, then Nour returns to base and rests', (tester) async {
    await tester.pumpWidget(
      _host(
        MotionScale.full,
        const MascotReaction(
          base: MascotMood.idle,
          initial: MascotMood.wave,
          hold: Duration(milliseconds: 300),
          size: 64,
          animate: false,
        ),
      ),
    );
    await tester.pump();
    expect(tester.widget<Mascot>(find.byType(Mascot)).mood, MascotMood.wave);
    expect(tester.binding.transientCallbackCount, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(tester.widget<Mascot>(find.byType(Mascot)).mood, MascotMood.idle);
    expect(tester.binding.transientCallbackCount, 0);
    await tester.pumpWidget(const SizedBox());
  });

  test('official slugs dress Nour; anything else wears nothing', () {
    expect(MascotCostume.forSlug('speed-run'), MascotCostume.speed);
    expect(MascotCostume.forSlug('minefield'), MascotCostume.minefield);
    expect(MascotCostume.forSlug('wager-party'), MascotCostume.wager);
    expect(MascotCostume.forSlug('sudden-death'), MascotCostume.suddenDeath);
    expect(MascotCostume.forSlug('trivia-bingo'), MascotCostume.bingo);
    expect(MascotCostume.forSlug('live-5'), MascotCostume.live);
    expect(MascotCostume.forSlug('showdown'), MascotCostume.showdown);
    expect(MascotCostume.forSlug('classic'), MascotCostume.none);
    expect(MascotCostume.forSlug(null), MascotCostume.none);
  });

  test('stars: half right earns one, three quarters two, all three', () {
    expect(starsFor(2, 6), 0);
    expect(starsFor(3, 6), 1);
    expect(starsFor(5, 6), 2);
    expect(starsFor(6, 6), 3);
    expect(starsFor(0, 0), 0);
  });
}
