import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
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
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show AnswerWay;
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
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

const _fact = 'A fact that comes with the answer.';

void main() {
  setUpAll(() {
    registerFallbackValue(_Request());
    registerFallbackValue(const RegionAnswer('fallback'));
  });

  testWidgets('a badge told while the play is on is kept for the result page', (tester) async {
    final detail = fixtureDetail('mcq-1');
    final socket = FakeGameSocket();
    addTearDown(socket.closeEvents);
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(_Repo()),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
      ],
      socket: socket,
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // The first play of a session: nothing has asked for the queue yet.
    socket.push('badge:unlocked', {
      'badges': [
        {'slug': 'first-play', 'level': 1},
      ],
      'xpGain': 50,
    });
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
    final kept = container.read(badgeUnlockQueueProvider.notifier).drain();
    expect(kept.single['slug'], 'first-play');
  });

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
          when(
            () => repo.check(
              any(),
              version: any(named: 'version'),
              itemId: any(named: 'itemId'),
              payload: any(named: 'payload'),
              modeId: any(named: 'modeId'),
            ),
          ).thenAnswer((_) async => const CheckResult(explanation: _fact));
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
          expect(find.byType(AnswerPanel), findsNothing);
          // Answer every question (mcq and true/false): tap the first choice and let the "+N"
          // flight run. The question stays, with its fact, until the next button is tapped.
          final total = detail.doc!.items.length;
          var answered = 0;
          for (var q = 0; q < 12; q++) {
            final input = find.byWidgetPredicate((w) => w is McqOptions || w is TrueFalseInput);
            if (input.evaluate().isEmpty) break;
            expectNoEmojiText(tester);
            await tester.tap(
              find.descendant(of: input, matching: find.byType(Squishy)).first,
              warnIfMissed: false,
            );
            answered++;
            for (var i = 0; i < 30; i++) {
              await tester.pump(const Duration(milliseconds: 60));
            }
            expect(tester.takeException(), isNull);
            expect(find.byType(AnswerPanel), findsOneWidget, reason: 'question $answered waits');
            expect(find.text(_fact), findsOneWidget);
            expect(find.text('$answered / $total'), findsOneWidget);
            expectNoEmojiText(tester);
            final next = find.byKey(AnswerPanel.nextKey);
            final last = answered == total;
            final label = switch ((locale == en, last)) {
              (true, false) => 'Next',
              (true, true) => 'See the result',
              (false, false) => 'كمّل',
              (false, true) => 'شوف النتيجة',
            };
            expect(find.descendant(of: next, matching: find.text(label)), findsOneWidget);
            await tester.ensureVisible(next);
            await tester.tap(next);
            for (var i = 0; i < 12; i++) {
              await tester.pump(const Duration(milliseconds: 60));
            }
          }
          expect(answered, total);
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(log.where((l) => l.contains('/results')), isNotEmpty, reason: '$log');
        },
      );
    }
  }

  testWidgets('a miss names the right answer, and a small phone still shows it with the way on', (
    tester,
  ) async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    when(
      () => repo.check(
        any(),
        version: any(named: 'version'),
        itemId: any(named: 'itemId'),
        payload: any(named: 'payload'),
        modeId: any(named: 'modeId'),
      ),
    ).thenAnswer((_) async => const CheckResult(explanation: _fact));
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'speed-run'),
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
      ],
    );
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final session = playSessionProvider(PlayArgs(quizId: detail.id, modeRef: 'speed-run'));
    final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
    final first = container.read(session).items.first;
    final options = first.input.options!;
    final right = options.firstWhere(
      (o) => o.id == (fixtureAnswers('mcq-1')[first.id]!['input'] as Map)['correctOptionId'],
    );
    final wrong = options.firstWhere((o) => o.id != right.id);

    await tester.ensureVisible(find.text(wrong.text!));
    await tester.tap(find.text(wrong.text!));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(tester.takeException(), isNull);
    expect(find.text('Wrong'), findsOneWidget);
    expect(find.text('The right answer: ${right.text}'), findsOneWidget);
    expect(find.text(_fact), findsOneWidget);
    // The page moved up under the panel: the choices are in view, and so is the way on.
    expect(find.text(right.text!).hitTestable(), findsOneWidget);
    expect(find.text(wrong.text!).hitTestable(), findsOneWidget);
    expect(find.byKey(AnswerPanel.nextKey).hitTestable(), findsOneWidget);
    // A stray tap on the page does not move on.
    await tester.tap(find.text(right.text!));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(container.read(session).currentIndex, 0);
    expect(container.read(session).answers.length, 1);

    await tester.tap(find.byKey(AnswerPanel.nextKey));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.byType(AnswerPanel), findsNothing);
    expect(container.read(session).currentIndex, 1);

    // A question that runs out of time says so, with its answer.
    final second = container.read(session).items[1];
    container.read(session.notifier).onTimeUp();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(tester.takeException(), isNull);
    expect(find.text("Time's up"), findsOneWidget);
    final secondRight = second.input.options!.firstWhere(
      (o) => o.id == (fixtureAnswers('mcq-1')[second.id]!['input'] as Map)['correctOptionId'],
    );
    expect(find.text('The right answer: ${secondRight.text}'), findsOneWidget);
    expect(find.byKey(AnswerPanel.nextKey).hitTestable(), findsOneWidget);
  });

  testWidgets("Nour's line leaves after a moment; the answered question stays", (tester) async {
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
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
      ],
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final lines = find.byWidgetPredicate(
      (w) => w is Text && const {'Nice!', 'Great!', 'Oops!', 'Next time'}.contains(w.data),
    );
    await tester.tap(
      find.descendant(of: find.byType(McqOptions), matching: find.byType(Squishy)).first,
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(lines, findsOneWidget);
    expect(find.byType(AnswerPanel), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(lines, findsNothing);
    expect(find.byType(AnswerPanel), findsOneWidget);
    expect(find.text('1 / ${detail.doc!.items.length}'), findsOneWidget);
  });

  testWidgets('a CLASSIC quiz of questions plays one page at a time, in order, with «معرفش»', (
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
    expect(
      tester.widget<QuestionDots>(find.byType(QuestionDots)).onPick,
      isNull,
      reason: 'the dots show progress; no jumping between questions',
    );
    expect(tester.widget<QuestionDeck>(find.byType(QuestionDeck)).waiting, 5);
    expect(find.text('عدّي'), findsNothing);

    // The answer is typed on the card; no dock sits above the keyboard.
    expect(
      find.descendant(of: find.byType(QuestionCard), matching: find.byType(TextField)),
      findsOneWidget,
    );
    final field = tester.state<TypedAnswerFieldState>(find.byType(TypedAnswerField));

    // «معرفش» counts the question as a miss and shows its answer; it waits for «كمّل».
    await tester.tap(find.text('معرفش'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
    }
    expect(find.text('1 من 6'), findsOneWidget);
    expect(find.text('من غير إجابة'), findsOneWidget);
    expect(find.text('معرفش'), findsNothing);
    await tester.tap(find.text('كمّل'));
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

  testWidgets(
    'typing picked before the start holds for every choice question, with no way to switch',
    (tester) async {
      final detail = fixtureDetail('mcq-1');
      final repo = _Repo();
      when(() => repo.submitPlay(any(), any())).thenAnswer(
        (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
      );
      await pumpScreen(
        tester,
        PlayScreen(quizId: detail.id, modeRef: 'classic', answers: 'typing'),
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
      final session = playSessionProvider(
        PlayArgs(quizId: detail.id, modeRef: 'classic', answerWay: AnswerWay.typing),
      );
      final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
      String rightText(String itemId) {
        final input = fixtureAnswers('mcq-1')[itemId]!['input'] as Map;
        final options = (input['options'] as List).cast<Map<String, dynamic>>();
        return options.firstWhere((o) => o['id'] == input['correctOptionId'])['text'] as String;
      }

      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 60));
        }
      }

      Future<void> next() async {
        await tester.ensureVisible(find.byKey(AnswerPanel.nextKey));
        await tester.tap(find.byKey(AnswerPanel.nextKey));
        await settle();
      }

      // Typed from the first question on: a field on the card and no choices to look at.
      expect(find.byType(McqOptions), findsNothing);
      expect(
        find.descendant(of: find.byType(QuestionCard), matching: find.byType(TextField)),
        findsOneWidget,
      );
      expect(find.text('Show the choices'), findsNothing);
      expect(find.text('عدّي'), findsNothing);
      expect(find.text("I don't know"), findsOneWidget, reason: 'the way on when nothing comes');

      // The right choice answers as it is typed.
      final first = container.read(session).currentItem!;
      await tester.enterText(find.byType(TextField), rightText(first.id));
      await settle();
      expect(find.text('Correct!'), findsOneWidget);
      await next();

      // Typing stays for the next choice question; something that names no choice is wrong
      // once sent, and the right answer is shown.
      while (!typableChoices(container.read(session).currentItem!)) {
        await tester.tap(
          find.descendant(of: find.byType(TrueFalseInput), matching: find.byType(Squishy)).first,
        );
        await settle();
        await next();
      }
      final second = container.read(session).currentItem!;
      expect(find.byType(McqOptions), findsNothing);
      await tester.enterText(find.byType(TextField), 'zzzz');
      await tester.pump();
      expect(find.text('Wrong'), findsNothing, reason: 'nothing is judged before it is sent');
      await tester.tap(find.byKey(TypedAnswerField.sendKey));
      await settle();
      expect(tester.takeException(), isNull);
      expect(find.text('Wrong'), findsOneWidget);
      expect(find.text('The right answer: ${rightText(second.id)}'), findsOneWidget);
      expect(find.text('zzzz'), findsOneWidget, reason: 'the card keeps what was typed');
      expect(container.read(session).answers[second.id]!.correct, isFalse);
      await next();

      // «معرفش» is a miss that shows the right answer.
      while (!typableChoices(container.read(session).currentItem!)) {
        await tester.tap(
          find.descendant(of: find.byType(TrueFalseInput), matching: find.byType(Squishy)).first,
        );
        await settle();
        await next();
      }
      final third = container.read(session).currentItem!;
      await tester.ensureVisible(find.text("I don't know"));
      await tester.tap(find.text("I don't know"));
      await settle();
      expect(container.read(session).answers[third.id]!.passed, isTrue);
      expect(find.text('The right answer: ${rightText(third.id)}'), findsOneWidget);
    },
  );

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
