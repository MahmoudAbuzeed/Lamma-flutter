import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

void main() {
  testWidgets('every hue paints, in both directions, and text takes the pane colour', (
    tester,
  ) async {
    for (final locale in [en, arEG]) {
      await pumpScreen(
        tester,
        ListView(
          children: [
            for (final hue in PaneHue.values) GlassPane(hue: hue, child: Text('pane ${hue.name}')),
          ],
        ),
        locale: locale,
        motion: MotionScale.full,
      );
      expect(tester.takeException(), isNull);
    }
    final context = tester.element(find.text('pane amber'));
    expect(DefaultTextStyle.of(context).style.color, LammaPanes.of(PaneHue.amber).on);
  });

  testWidgets('a pane with onTap is tappable; one without is not wrapped', (tester) async {
    var taps = 0;
    await pumpScreen(
      tester,
      Column(
        children: [
          GlassPane(hue: PaneHue.teal, onTap: () => taps++, child: const Text('go')),
          const GlassPane(hue: PaneHue.ruby, child: Text('still')),
        ],
      ),
    );
    await tester.tap(find.text('go'));
    expect(taps, 1);
    expect(find.byType(Squishy), findsOneWidget);
  });

  testWidgets('StatChip shows its picture and reads left to right', (tester) async {
    await pumpScreen(
      tester,
      const Row(
        children: [StatChip(StatKind.xp, '+30'), StatChip(StatKind.coins, '120', pill: true)],
      ),
      locale: arEG,
    );
    expect(find.byType(Image), findsNWidgets(2));
    expect(tester.widget<Text>(find.text('+30')).textDirection, TextDirection.ltr);
  });

  testWidgets('LammaProgressBar clamps its value and fills from the start edge', (tester) async {
    await pumpScreen(
      tester,
      const SizedBox(width: 200, child: LammaProgressBar(value: 1.7)),
      locale: arEG,
    );
    final fill = tester.widget<FractionallySizedBox>(find.byType(FractionallySizedBox));
    expect(fill.widthFactor, 1);
    final align = tester.widget<Align>(
      find.ancestor(of: find.byType(FractionallySizedBox), matching: find.byType(Align)).first,
    );
    expect(align.alignment, AlignmentDirectional.centerStart);
  });
}
