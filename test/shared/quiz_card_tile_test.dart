import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/l10n/gen/l10n.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/format_label.dart';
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

  group('a topic', () {
    const topic = QuizCard(id: 't1', title: 'World capitals', itemCount: 320, drawCount: 10);

    test('counts the questions of a round, never the pool', () async {
      final english = await L10n.delegate.load(const Locale('en'));
      final egyptian = await L10n.delegate.load(const Locale('ar', 'EG'));
      expect(topic.questionsLabel(english), '10 questions a round');
      expect(topic.questionsLabel(egyptian), '10 أسئلة في الجولة');
      expect(_card.copyWith(itemCount: 12).questionsLabel(english), '12 questions');
    });

    testWidgets("a list row with the question count shows the round's", (tester) async {
      await pumpScreen(tester, const QuizCardTile(card: topic, horizontal: true, byline: true));
      expect(find.text('10 questions a round'), findsOneWidget);
      expect(find.textContaining('320'), findsNothing);
    });

    test('the new fields parse, and a server that sends none still does', () {
      final card = QuizCard.fromJson(const {'id': 't1', 'title': 'T', 'drawCount': 10});
      expect(card.isBank, isTrue);
      expect(QuizCard.fromJson(const {'id': 'q', 'title': 'Q'}).isBank, isFalse);

      final detail = QuizDetail.fromJson(const {
        'id': 't1',
        'title': 'T',
        'itemCount': 320,
        'drawCount': 10,
        'doc': null,
        'bank': {'drawCount': 10, 'total': 320, 'seen': 320, 'roundsLeft': 0, 'finished': true},
      });
      expect(detail.topicFinished, isTrue);
      expect(detail.bank!.fraction, 1);
      expect(detail.bank!.drawId, isNull);
      expect(QuizDetail.fromJson(const {'id': 'q', 'title': 'Q'}).bank, isNull);

      final result = PlayResult.fromJson(const {
        'playId': 'p1',
        'bank': {'drawCount': 10, 'total': 320, 'seen': 10, 'roundsLeft': 95, 'finished': false},
      });
      expect(result.bank!.seen, 10);
      expect(PlayResult.fromJson(const {'playId': 'p2'}).bank, isNull);
    });
  });
}
