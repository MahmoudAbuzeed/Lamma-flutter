import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:lottie/lottie.dart';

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
  test('every mood has a vector cat in the bundle', () async {
    for (final mood in MascotMood.values) {
      final file = File(mood.asset);
      expect(file.existsSync(), isTrue, reason: '$mood');
      final composition = await LottieComposition.fromBytes(file.readAsBytesSync());
      expect(composition.durationFrames, greaterThan(0), reason: '$mood');
      expect(composition.images, isEmpty, reason: '$mood draws vectors only');
    }
  });

  testWidgets('every mood lays out, and a static Nour owns no tickers', (tester) async {
    for (final mood in MascotMood.values) {
      await tester.pumpWidget(
        _host(MotionScale.full, Mascot(size: 64, mood: mood, animate: false)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: '$mood');
      expect(tester.binding.transientCallbackCount, 0, reason: '$mood');
      expect(tester.getSize(find.byType(Mascot)), const Size(64, 80));
    }
  });

  testWidgets('an animated Nour plays, and holds still when told or under reduced motion', (
    tester,
  ) async {
    Lottie lottie() => tester.widget<Lottie>(find.byType(Lottie));
    await tester.pumpWidget(_host(MotionScale.full, const Mascot(size: 64)));
    expect(lottie().animate, isTrue);
    await tester.pumpWidget(_host(MotionScale.full, const Mascot(size: 64, animate: false)));
    expect(lottie().animate, isFalse);
    await tester.pumpWidget(_host(MotionScale.reduced, const Mascot(size: 64)));
    expect(lottie().animate, isFalse);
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
    expect(tester.widget<Mascot>(find.byType(Mascot)).animate, isTrue);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(tester.widget<Mascot>(find.byType(Mascot)).mood, MascotMood.idle);
    expect(tester.widget<Mascot>(find.byType(Mascot)).animate, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  test('stars: half right earns one, three quarters two, all three', () {
    expect(starsFor(2, 6), 0);
    expect(starsFor(3, 6), 1);
    expect(starsFor(5, 6), 2);
    expect(starsFor(6, 6), 3);
    expect(starsFor(0, 0), 0);
  });
}
