import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/shared/widgets/quiz_card_tile.dart';

import '../helpers/pump_screen.dart';

const _card = QuizCard(
  id: 'f1',
  title: 'Capitals of Africa',
  description: 'Fifty-four capitals, one map.',
  format: QuizFormat.multipleChoice,
  plays: 42,
  estimatedSeconds: 120,
  defaultModeId: 'classic',
  avgScorePct: 63,
);

void main() {
  testWidgets('a rail card turns over to its description and a quick Play', (tester) async {
    final nav = await pumpScreen(tester, const Center(child: QuizCardTile(card: _card)));
    expect(find.byTooltip('Flip for details'), findsOneWidget);
    expect(find.text('Fifty-four capitals, one map.'), findsNothing);
    await tester.tap(find.byTooltip('Flip for details'));
    await settle(tester);
    expect(find.text('Fifty-four capitals, one map.'), findsOneWidget);
    expect(find.text('Avg. score 63%'), findsOneWidget);
    await tester.tap(find.text("Let's play!"));
    await settle(tester);
    expect(nav, contains('/quiz/f1?mode=classic'));
  });

  testWidgets('the list row never turns', (tester) async {
    await pumpScreen(tester, const QuizCardTile(card: _card, horizontal: true));
    expect(find.byTooltip('Flip for details'), findsNothing);
  });

  testWidgets('both faces fit a narrow phone at large text', (tester) async {
    final long = _card.copyWith(
      title: 'A very long quiz title that keeps going and going well past two lines',
      description: 'Description ' * 20,
    );
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: Center(child: QuizCardTile(card: long)),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Flip for details'));
    await settle(tester);
    expect(tester.takeException(), isNull);
  });
}
