import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/shared/motion/motion.dart';

import '../../helpers/pump_screen.dart';

List<Option> _options(int n) => [for (var i = 0; i < n; i++) Option(id: 'o$i', text: 'Option $i')];

void main() {
  testWidgets('three word options stack instead of leaving a hole in a 2x2 grid', (tester) async {
    await pumpScreen(
      tester,
      SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: McqOptions(
          options: _options(3),
          picked: null,
          pickState: PickState.none,
          onPick: (_) {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(GridView), findsNothing);
    final tops = [for (var i = 0; i < 3; i++) tester.getTopLeft(find.text('Option $i')).dy];
    expect(tops[0] < tops[1] && tops[1] < tops[2], isTrue);
  });

  testWidgets('long labels stack and lay out', (tester) async {
    await pumpScreen(
      tester,
      SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: McqOptions(
          options: [
            for (var i = 0; i < 4; i++)
              Option(id: 'o$i', text: 'A rather long option label number $i, to wrap'),
          ],
          picked: null,
          pickState: PickState.none,
          onPick: (_) {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(GridView), findsNothing);
  });

  testWidgets('four options keep the 2x2 grid', (tester) async {
    await pumpScreen(
      tester,
      SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: McqOptions(
          options: _options(4),
          picked: null,
          pickState: PickState.none,
          onPick: (_) {},
        ),
      ),
    );
    expect(find.byType(GridView), findsOneWidget);
  });

  testWidgets('a pick that can still change keeps every option tappable', (tester) async {
    final picks = <String>[];
    String? picked;
    await pumpScreen(
      tester,
      StatefulBuilder(
        builder: (context, setState) => SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: McqOptions(
            options: _options(4),
            picked: picked,
            pickState: picked == null ? PickState.none : PickState.selected,
            canRepick: true,
            onPick: (o) => setState(() {
              picks.add(o.id);
              picked = o.id;
            }),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Option 0'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Option 2'));
    await tester.pumpAndSettle();
    expect(picks, ['o0', 'o2']);
    final enabled = tester.widgetList<Squishy>(find.byType(Squishy)).where((s) => s.enabled);
    expect(enabled.length, 4);
  });

  testWidgets('a sent pick locks the options', (tester) async {
    final picks = <String>[];
    await pumpScreen(
      tester,
      SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: McqOptions(
          options: _options(4),
          picked: 'o1',
          pickState: PickState.pending,
          onPick: (o) => picks.add(o.id),
        ),
      ),
    );
    await tester.tap(find.text('Option 3'));
    await tester.pumpAndSettle();
    expect(picks, isEmpty);
  });

  testWidgets('a right "false" is named in green, with no red mark in the box', (tester) async {
    await pumpScreen(
      tester,
      Padding(
        padding: const EdgeInsets.all(16),
        child: TrueFalseInput(picked: false, pickState: PickState.correct, onPick: (_) {}),
      ),
    );
    const colors = LammaColors.light;
    final box = find.byType(AnimatedContainer).first;
    final label = find.descendant(of: box, matching: find.text('False'));
    expect(label, findsOneWidget);
    expect(tester.widget<Text>(label).style?.color, colors.correct);
    final mark = tester.widget<Icon>(
      find.descendant(of: box, matching: find.byIcon(LammaIcons.cancelCircle)),
    );
    expect(mark.color, colors.correct);
  });
}
