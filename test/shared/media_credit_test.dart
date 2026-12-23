import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_answer_input.dart';
import 'package:lamma/features/match/presentation/party/party_parts.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/play/prompts/prompt_view.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../helpers/pump_screen.dart';

const _credit = 'Jane Doe, CC BY-SA 4.0, Wikimedia Commons';

PreloadEntry _picture(String id, {String? credit}) => PreloadEntry(
  id: id,
  assetId: 'cat-$id',
  kind: 'image',
  status: 'READY',
  url: 'https://cdn.test/$id/800.webp',
  variants: {'800': 'https://cdn.test/$id/800.webp'},
  attribution: credit,
);

void main() {
  testWidgets('a narrow chip shortens the author, never the licence', (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Center(
          child: MediaCredit(credit: 'Ricardo Liberato of a very long name, CC BY-SA 2.0'),
        ),
      ),
      locale: en,
    );
    expect(find.text(', CC BY-SA 2.0'), findsOneWidget);
    final licence = tester.renderObject<RenderParagraph>(find.text(', CC BY-SA 2.0'));
    expect(licence.didExceedMaxLines, isFalse);
  });

  testWidgets('a credit shows as a chip and opens in full; no credit, no chip', (tester) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: Column(
          children: [
            MediaCredit(credit: _credit),
            MediaCredit(credit: ' '),
          ],
        ),
      ),
      locale: en,
    );
    // Author, licence and source are drawn apart so only the licence never shortens.
    expect(find.text('Jane Doe'), findsOneWidget);
    expect(find.text(', CC BY-SA 4.0'), findsOneWidget);
    expect(find.text(', Wikimedia Commons'), findsOneWidget);
    expect(find.bySemanticsLabel('Picture credit: $_credit'), findsOneWidget);
    await tester.tap(find.byType(MediaCredit).first);
    await tester.pump();
    expect(find.byType(SnackBar), findsOneWidget);
  });

  testWidgets('a party question shows a slide’s picture and its credit', (tester) async {
    const item = MatchItem(
      item: QuizItem(
        id: 'sl0',
        prompt: ItemPrompt(kind: PromptKind.text, text: 'Which film is this?'),
        input: ItemInput(kind: InputKind.typed),
        mediaId: 'img1',
      ),
      preload: [],
    );
    await pumpScreen(
      tester,
      Scaffold(
        body: PartyQuestionCard(
          item: item.copyWith(preload: [_picture('img1', credit: _credit)]),
          total: 5,
          direction: TextDirection.ltr,
        ),
      ),
      locale: en,
    );
    final image = tester.widget<ZoomableImage>(find.byType(ZoomableImage));
    expect(image.url, 'https://cdn.test/img1/800.webp#cat-img1');
    expect(image.credit, _credit);
    expect(find.text('Which film is this?'), findsOneWidget);
  });

  testWidgets('option pictures reach the choices in a live match', (tester) async {
    final item = MatchItem(
      item: const QuizItem(
        id: 'f1',
        prompt: ItemPrompt(kind: PromptKind.text, text: 'Which flag?'),
        input: ItemInput(
          kind: InputKind.mcq,
          options: [
            Option(id: 'a', mediaId: 'flagA'),
            Option(id: 'b', text: 'Brazil'),
          ],
        ),
      ),
      preload: [_picture('flagA')],
    );
    await pumpScreen(
      tester,
      Scaffold(
        body: LiveAnswerInput(item: item, answered: false, onAnswer: (_) async {}),
      ),
      locale: en,
    );
    final options = tester.widget<McqOptions>(find.byType(McqOptions));
    expect(options.mediaUrl!('flagA'), 'https://cdn.test/flagA/800.webp#cat-flagA');
    expect(options.mediaUrl!('missing'), isNull);
  });
}
