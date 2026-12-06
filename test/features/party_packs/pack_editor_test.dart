import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/party_packs/presentation/pack_editor_screen.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/studio/data/studio_repository.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Studio extends Mock implements StudioRepository;

/// Opens the editor over a launcher and keeps what it pops with.
class _Launcher extends StatefulWidget {
  const _Launcher({required this.onResult});

  final ValueChanged<QuizCard?> onResult;

  @override
  State<_Launcher> createState() => _LauncherState();
}

class _LauncherState extends State<_Launcher> {
  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(
      onPressed: () async {
        final card = await Navigator.of(context)
            .push<QuizCard>(MaterialPageRoute(builder: (_) => const PackEditorScreen()));
        widget.onResult(card);
      },
      child: const Text('open'),
    ),
  );
}

void main() {
  late _Studio studio;
  const card = QuizCard(id: 'p1', title: 'Family night');

  setUp(() {
    studio = _Studio();
    when(
      () => studio.create(
        title: any(named: 'title'),
        format: any(named: 'format'),
        lang: any(named: 'lang'),
      ),
    ).thenAnswer((_) async => const StudioDraft(card: card, doc: {}));
    when(() => studio.saveDraft(any(), any()))
        .thenAnswer((_) async => const StudioDraft(card: card, doc: {}));
    when(() => studio.publish(any(), visibility: any(named: 'visibility'))).thenAnswer(
      (_) async => {
        'id': 'p1',
        'title': 'Family night',
        'format': 'CLASSIC',
        'status': 'PRIVATE',
        'publishedVersion': 1,
        'itemCount': 5,
      },
    );
  });

  Future<QuizCard?> Function() open(WidgetTester tester) {
    QuizCard? result;
    var done = false;
    return () async {
      await pumpScreen(
        tester,
        _Launcher(
          onResult: (c) {
            result = c;
            done = true;
          },
        ),
        overrides: [studioRepositoryProvider.overrideWithValue(studio)],
      );
      await tester.tap(find.text('open'));
      await settle(tester);
      return done ? result : null;
    };
  }

  Future<void> fill(WidgetTester tester, int count) async {
    await tester.enterText(find.byType(TextField).at(0), 'Family night');
    for (var i = 0; i < count; i++) {
      if (i > 0) {
        await tester.tap(find.text('Add a question'));
        await tester.pump();
      }
      // The name, then five fields per question: the question and its four choices, the
      // first one marked right.
      await tester.enterText(find.byType(TextField).at(1 + 5 * i), 'Question ${i + 1}?');
      await tester.enterText(find.byType(TextField).at(2 + 5 * i), 'Answer ${i + 1}');
      await tester.enterText(find.byType(TextField).at(3 + 5 * i), 'Wrong ${i + 1}');
      await tester.pump();
    }
  }

  testWidgets('five ready questions publish a private pack and hand it back', (tester) async {
    QuizCard? picked;
    await pumpScreen(
      tester,
      _Launcher(onResult: (c) => picked = c),
      overrides: [studioRepositoryProvider.overrideWithValue(studio)],
    );
    await tester.tap(find.text('open'));
    await settle(tester);
    expect(find.text('New pack'), findsOneWidget);

    await fill(tester, 5);
    expect(find.text('Done (5 ready)'), findsOneWidget);
    await tester.tap(find.text('Done (5 ready)'));
    await settle(tester);

    verify(() => studio.create(title: 'Family night', format: 'CLASSIC', lang: 'en')).called(1);
    final patch =
        verify(() => studio.saveDraft('p1', captureAny())).captured.last as Map<String, dynamic>;
    final doc = patch['doc'] as Map<String, dynamic>;
    expect(patch['title'], 'Family night');
    expect(doc['format'], 'CLASSIC');
    expect((doc['items'] as List).length, 5);
    final input = ((doc['items'] as List).first as Map)['input'] as Map;
    expect(input['kind'], 'mcq');
    final options = (input['options'] as List).cast<Map<String, dynamic>>();
    expect(options.map((o) => o['text']), ['Answer 1', 'Wrong 1']);
    expect(input['correctOptionId'], options.first['id']);
    expect((doc['settings'] as Map)['allowedInputs'], ['mcq']);
    verify(() => studio.publish('p1', visibility: 'private')).called(1);
    expect(picked?.id, 'p1');
    expect(picked?.status, 'PRIVATE');
  });

  testWidgets('fewer than five ready questions are not enough for a party', (tester) async {
    await open(tester)();
    await fill(tester, 3);
    await tester.tap(find.text('Done (3 ready)'));
    await tester.pump();
    expect(find.text('At least 5 ready questions'), findsOneWidget);
    verifyNever(() => studio.publish(any(), visibility: any(named: 'visibility')));
    // Leave without waiting for the autosave.
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a question has choices only, never a typed answer', (tester) async {
    await open(tester)();
    expect(find.text('Typed answer'), findsNothing);
    expect(find.text('Choice 4'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a typed question from before keeps its answer and waits for a wrong choice', (
    tester,
  ) async {
    when(() => studio.get('p1')).thenAnswer(
      (_) async => StudioDraft(
        card: card,
        doc: {
          'version': 1,
          'format': 'CLASSIC',
          'settings': {
            'defaultInput': 'typed',
            'allowedInputs': ['typed'],
          },
          'items': [
            for (var i = 1; i <= 5; i++)
              {
                'id': 'q$i',
                'prompt': {'kind': 'text', 'text': 'Question $i?'},
                'input': {'kind': 'typed'},
                'answer': {'canonical': 'Answer $i', 'aliases': <String>[]},
              },
          ],
        },
      ),
    );
    await pumpScreen(
      tester,
      const PackEditorScreen(quizId: 'p1'),
      overrides: [studioRepositoryProvider.overrideWithValue(studio)],
    );
    await settle(tester);
    expect(find.text('Answer 1'), findsOneWidget, reason: 'the answer is the first choice');
    expect(find.text('Add at least one wrong choice'), findsWidgets);
    await tester.tap(find.textContaining('Done'));
    await tester.pump();
    expect(find.text('Question 1 needs a wrong choice'), findsOneWidget);
    verifyNever(() => studio.publish(any(), visibility: any(named: 'visibility')));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a pack needs a name first', (tester) async {
    await open(tester)();
    await tester.tap(find.text('Done'));
    await tester.pump();
    expect(find.text('Give the pack a name first'), findsOneWidget);
  });
}
