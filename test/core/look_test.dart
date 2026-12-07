import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';

Widget _host(LammaLook look, MotionScale scale, Widget child) => MaterialApp(
  theme: buildLammaTheme(Brightness.light, look),
  home: MotionScope(
    scale: scale,
    child: Center(child: SizedBox(width: 200, height: 200, child: child)),
  ),
);

/// Finds the overlay layers the bursts paint on (CustomPaint under the root overlay that
/// the host itself does not have).
int _paints(WidgetTester tester) => tester.widgetList(find.byType(CustomPaint)).length;

void main() {
  group('the theme carries the look', () {
    test('colours, panes and feel all follow it', () {
      for (final b in Brightness.values) {
        final classic = buildLammaTheme(b);
        final blossom = buildLammaTheme(b, LammaLook.blossom);
        expect(classic.extension<LammaColors>(), LammaColors.of(LammaLook.classic, b));
        expect(blossom.extension<LammaColors>(), LammaColors.of(LammaLook.blossom, b));
        expect(blossom.extension<LammaFeel>(), LammaFeel.blossom);
        expect(blossom.colorScheme.primary, isNot(classic.colorScheme.primary));
      }
    });

    testWidgets('context.pane reads the look, so the brand pane turns pink', (tester) async {
      late PanePalette classic;
      late PanePalette blossom;
      await tester.pumpWidget(
        _host(
          LammaLook.classic,
          MotionScale.off,
          Builder(builder: (c) => Text('${classic = c.pane(PaneHue.teal)}')),
        ),
      );
      await tester.pumpWidget(
        _host(
          LammaLook.blossom,
          MotionScale.off,
          Builder(builder: (c) => Text('${blossom = c.pane(PaneHue.teal)}')),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      expect(classic.top, LammaPanes.of(PaneHue.teal).top);
      expect(blossom.top, LammaPanes.of(PaneHue.teal, LammaLook.blossom).top);
      expect(blossom.top, isNot(classic.top));
    });
  });

  group('Squishy', () {
    Future<double> pressedScale(WidgetTester tester, LammaLook look) async {
      await tester.pumpWidget(
        _host(
          look,
          MotionScale.full,
          Squishy(onTap: () {}, child: const SizedBox(width: 80, height: 80)),
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      final gesture = await tester.startGesture(tester.getCenter(find.byType(Squishy)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      final scale = tester
          .widget<Transform>(
            find.descendant(of: find.byType(Squishy), matching: find.byType(Transform)),
          )
          .transform
          .storage[0];
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      return scale;
    }

    testWidgets('classic sinks to 0.96, Blossom twice as deep', (tester) async {
      expect(await pressedScale(tester, LammaLook.classic), closeTo(0.96, 0.001));
      expect(await pressedScale(tester, LammaLook.blossom), closeTo(0.92, 0.001));
    });

    testWidgets('Blossom bounces past full size on release, classic never does', (tester) async {
      for (final (look, bounces) in [(LammaLook.classic, false), (LammaLook.blossom, true)]) {
        await tester.pumpWidget(
          _host(
            look,
            MotionScale.full,
            Squishy(onTap: () {}, child: const SizedBox.square(dimension: 80)),
          ),
        );
        await tester.pump(const Duration(seconds: 1));
        final gesture = await tester.startGesture(tester.getCenter(find.byType(Squishy)));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));
        await gesture.up();
        var peak = 0.0;
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 16));
          final t = tester.widget<Transform>(
            find.descendant(of: find.byType(Squishy), matching: find.byType(Transform)),
          );
          final s = t.transform.storage[0];
          if (s > peak) peak = s;
        }
        expect(peak > 1.0005, bounces, reason: look.name);
        await tester.pump(const Duration(seconds: 1));
      }
    });
  });

  group('decoration waits for the look and for full motion', () {
    testWidgets('AmbientSparkles draws only in Blossom with full motion', (tester) async {
      for (final (look, scale, draws) in [
        (LammaLook.classic, MotionScale.full, false),
        (LammaLook.blossom, MotionScale.reduced, false),
        (LammaLook.blossom, MotionScale.full, true),
      ]) {
        await tester.pumpWidget(_host(look, scale, const AmbientSparkles()));
        // Past the theme's own lerp, so only the drift could still be ticking.
        await tester.pump(const Duration(seconds: 1));
        final painted = find.descendant(
          of: find.byType(AmbientSparkles),
          matching: find.byType(CustomPaint),
        );
        expect(painted, draws ? findsOneWidget : findsNothing, reason: '$look $scale');
        expect(tester.binding.transientCallbackCount > 0, draws, reason: '$look $scale ticker');
      }
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('SparkleBurst twinkles once in Blossom and cleans up', (tester) async {
      for (final (look, scale, shows) in [
        (LammaLook.classic, MotionScale.full, false),
        (LammaLook.blossom, MotionScale.off, false),
        (LammaLook.blossom, MotionScale.full, true),
      ]) {
        late BuildContext ctx;
        await tester.pumpWidget(
          _host(look, scale, Builder(builder: (c) => SizedBox.expand(child: Text('${ctx = c}')))),
        );
        final before = _paints(tester);
        SparkleBurst.fromWidget(ctx);
        await tester.pump();
        expect(_paints(tester) > before, shows, reason: '$look $scale');
        await tester.pump(SparkleBurst.duration + const Duration(milliseconds: 50));
        await tester.pump();
        expect(_paints(tester), before, reason: '$look $scale removed');
      }
    });

    testWidgets('heart confetti runs and removes itself', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        _host(LammaLook.blossom, MotionScale.full, Builder(builder: (c) => Text('${ctx = c}'))),
      );
      final before = _paints(tester);
      ConfettiBurst.show(ctx, count: 30);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(_paints(tester), greaterThan(before));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(_paints(tester), before);
    });
  });

  test('a cue with a Blossom version plays it only in Blossom', () {
    expect(Sfx.correct.fileFor(LammaLook.classic), 'correct.wav');
    expect(Sfx.correct.fileFor(LammaLook.blossom), 'correct_blossom.wav');
    expect(Sfx.wrong.fileFor(LammaLook.classic), 'wrong.wav');
    expect(Sfx.wrong.fileFor(LammaLook.blossom), 'wrong_blossom.wav');
    expect(Sfx.tick.fileFor(LammaLook.blossom), 'tick.wav');
  });

  test('every cue and its Blossom version is a file in assets/sfx', () {
    for (final cue in Sfx.values) {
      for (final name in {cue.file, ?cue.blossom}) {
        expect(File('assets/sfx/$name').existsSync(), isTrue, reason: name);
      }
    }
  });
}
