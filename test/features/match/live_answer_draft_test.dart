import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_answer_input.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';

import '../../helpers/pump_screen.dart';

MatchItem _mcq() => const MatchItem(
  item: QuizItem(
    id: 'q1',
    prompt: ItemPrompt(kind: PromptKind.text, text: 'Capital of Egypt?'),
    input: ItemInput(
      kind: InputKind.mcq,
      options: [
        Option(id: 'a', text: 'Cairo'),
        Option(id: 'b', text: 'Giza'),
        Option(id: 'c', text: 'Aswan'),
      ],
    ),
  ),
);

MatchItem _trueFalse() => const MatchItem(
  item: QuizItem(
    id: 'q2',
    prompt: ItemPrompt(kind: PromptKind.text, text: 'Cairo is in Egypt.'),
    input: ItemInput(kind: InputKind.trueFalse),
  ),
);

/// The border of the option tile that shows [text].
Color _edgeOf(WidgetTester tester, String text) {
  final box = tester.widget<AnimatedContainer>(
    find.ancestor(of: find.text(text), matching: find.byType(AnimatedContainer)).first,
  );
  final shape = (box.decoration! as ShapeDecoration).shape as OutlinedBorder;
  return shape.side.color;
}

void main() {
  testWidgets('a party answer shows as chosen and can be changed before it is sent', (
    tester,
  ) async {
    final drafts = <AnswerPayload?>[];
    await pumpScreen(
      tester,
      Scaffold(
        body: LiveAnswerInput(
          item: _mcq(),
          answered: false,
          onAnswer: (_) async => fail('a draft never sends on its own'),
          onDraft: drafts.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final brand = LammaColors.light.saffron;

    await tester.tap(find.text('Giza'));
    await tester.pumpAndSettle();
    expect(drafts.last?.toJson(), {'optionId': 'b'});
    expect(_edgeOf(tester, 'Giza'), brand);

    await tester.tap(find.text('Cairo'));
    await tester.pumpAndSettle();
    expect(drafts.last?.toJson(), {'optionId': 'a'});
    expect(_edgeOf(tester, 'Cairo'), brand);
    expect(_edgeOf(tester, 'Giza'), isNot(brand));
  });

  testWidgets('a party true/false pick can be changed before it is sent', (tester) async {
    final drafts = <AnswerPayload?>[];
    await pumpScreen(
      tester,
      Scaffold(
        body: LiveAnswerInput(
          item: _trueFalse(),
          answered: false,
          onAnswer: (_) async {},
          onDraft: drafts.add,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('True'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('False'));
    await tester.pumpAndSettle();
    expect(drafts.map((d) => d?.toJson()), [
      {'value': true},
      {'value': false},
    ]);
  });

  testWidgets('a solo pick still locks the options at once', (tester) async {
    final sent = <AnswerPayload>[];
    await pumpScreen(
      tester,
      Scaffold(
        body: McqOptions(
          options: _mcq().item.input.options!,
          picked: 'b',
          pickState: PickState.pending,
          onPick: (o) => sent.add(OptionAnswer(o.id)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cairo'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty);
  });
}
