import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/inputs/discrete_inputs.dart';
import 'package:lamma/features/play/inputs/typed_answer_field.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/play/renderers/question_deck.dart';
import 'package:lamma/features/play/renderers/renderers.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _Request extends Fake implements PlayRequest;

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

void main() {
  setUpAll(() => registerFallbackValue(_Request()));

  for (final motion in MotionScale.values) {
    for (final locale in [arEG, en]) {
      testWidgets(
        'mcq play at ${motion.name} motion, ${locale.languageCode}: intro, flip, answers',
        (tester) async {
          final detail = fixtureDetail('mcq-1');
          final repo = _Repo();
          when(() => repo.submitPlay(any(), any())).thenAnswer(
            (_) async =>
                const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
          );
          final log = await pumpScreen(
            tester,
            PlayScreen(quizId: detail.id, modeRef: 'classic'),
            locale: locale,
            motion: motion,
            overrides: [
              quizDetailProvider(detail.id).overrideWith((ref) async => detail),
              quizRepositoryProvider.overrideWithValue(repo),
              progressVersionProvider.overrideWith(_Version.new),
              soundEnabledProvider.overrideWith(_SoundOff.new),
              revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
            ],
          );
          // Preload, 3-2-1, go, then the intro turns into the first question.
          for (var i = 0; i < 40; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.byType(McqOptions), findsOneWidget);
          expectNoEmojiText(tester);
          // Answer every question (mcq and true/false): tap the first choice, then let the reveal
          // beat, the "+N" flight and the page turn run.
          for (var q = 0; q < 12; q++) {
            final input = find.byWidgetPredicate((w) => w is McqOptions || w is TrueFalseInput);
            if (input.evaluate().isEmpty) break;
            expectNoEmojiText(tester);
            await tester.tap(
              find.descendant(of: input, matching: find.byType(Squishy)).first,
              warnIfMissed: false,
            );
            for (var i = 0; i < 20; i++) {
              await tester.pump(const Duration(milliseconds: 60));
            }
          }
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(log.where((l) => l.contains('/results')), isNotEmpty, reason: '$log');
        },
      );
    }
  }

  testWidgets('a CLASSIC quiz of questions plays one page at a time with skip and next', (
    tester,
  ) async {
    final detail = fixtureDetail('classic-1', layout: 'paged');
    final answers = fixtureAnswers('classic-1');
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      locale: arEG,
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
      ],
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ClassicList), findsNothing);
    expect(find.byType(PagedRenderer), findsOneWidget);
    expect(find.text('1 من 6'), findsOneWidget);
    expect(find.text('مصر'), findsOneWidget);
    expect(find.text('السعودية'), findsNothing, reason: 'only the question shown');
    expect(find.byType(QuestionCard), findsOneWidget);
    expect(find.byType(QuestionDots), findsOneWidget);
    expect(tester.widget<QuestionDeck>(find.byType(QuestionDeck)).waiting, 5);

    // The answer is typed on the card; no dock sits above the keyboard.
    expect(
      find.descendant(of: find.byType(QuestionCard), matching: find.byType(TextField)),
      findsOneWidget,
    );
    final field = tester.state<TypedAnswerFieldState>(find.byType(TypedAnswerField));

    // «عدّي» skips an open question.
    await tester.tap(find.text('عدّي'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('2 من 6'), findsOneWidget);
    // The same field moved to the next card, so the keyboard never went down.
    expect(tester.state<TypedAnswerFieldState>(find.byType(TypedAnswerField)), same(field));
    expect(
      find.descendant(of: find.byType(QuestionCard), matching: find.byType(TextField)),
      findsOneWidget,
    );

    // A right answer, then «كمّل» moves on without waiting for the reveal.
    final second = answers.values.elementAt(1)['answer'] as Map;
    await tester.enterText(find.byType(TextField), second['canonical'] as String);
    await tester.pump();
    expect(find.text('كمّل'), findsOneWidget);
    await tester.tap(find.text('كمّل'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('3 من 6'), findsOneWidget);
  });

  testWidgets('leaving the app mid-quiz is said on return, and the play goes on', (tester) async {
    final detail = fixtureDetail('mcq-1');
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(RevealHoldPolicy.none),
      ],
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(McqOptions), findsOneWidget);
    // A call banner is not leaving.
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.pump();
    }
    expect(find.byType(SnackBar), findsNothing);
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
      await tester.pump();
    }
    expect(
      find.text("You left the app during the quiz, so this play won't go on the leaderboard."),
      findsOneWidget,
    );
    expect(find.byType(McqOptions), findsOneWidget);
    verifyNever(() => repo.submitPlay(any(), any()));
  });

  testWidgets('the give-up dialog says the clock runs, and closes when the play ends under it', (
    tester,
  ) async {
    final detail = fixtureDetail('mcq-1');
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    final log = await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(RevealHoldPolicy.none),
      ],
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byTooltip('Leave the quiz'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.text('The clock is still running.'), findsOneWidget);

    final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
    container
        .read(playSessionProvider(PlayArgs(quizId: detail.id, modeRef: 'classic')).notifier)
        .giveUp();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(AlertDialog), findsNothing);
    expect(log.last, contains('/results'));
  });

  for (final locale in [arEG, en]) {
    testWidgets('a topic with no round left says so and points at the others '
        '(${locale.languageCode})', (tester) async {
      final detail = asTopic(fixtureDetail('mcq-1'), finished: true);
      final nav = await pumpScreen(
        tester,
        PlayScreen(quizId: detail.id, modeRef: 'classic'),
        locale: locale,
        overrides: [
          quizDetailProvider(detail.id).overrideWith((ref) async => detail),
          quizRepositoryProvider.overrideWithValue(_Repo()),
          soundEnabledProvider.overrideWith(_SoundOff.new),
        ],
      );
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
      if (locale != en) return;
      expect(find.text('You finished this topic'), findsOneWidget);
      expect(find.textContaining('Something went wrong'), findsNothing);
      await tester.tap(find.text('Other topics'));
      await settle(tester);
      expect(nav.single, '/topics');
    });
  }
}
