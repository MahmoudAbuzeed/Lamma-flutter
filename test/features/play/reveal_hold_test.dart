import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/hud/streak_banner.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
import 'play_session_test.dart' show ready;

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _FakeRequest extends Fake implements PlayRequest;

/// Short holds so a test waits milliseconds, not the real beat.
const _short = RevealHoldPolicy(
  paged: Duration(milliseconds: 60),
  quizTimer: Duration(milliseconds: 30),
  fatal: Duration(milliseconds: 60),
);

ProviderContainer _container(QuizDetail detail, {_Repo? repo}) {
  registerFallbackValue(_FakeRequest());
  registerFallbackValue(const RegionAnswer('fallback'));
  final quizzes = repo ?? _Repo();
  when(() => quizzes.submitPlay(any(), any())).thenAnswer(
    (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
  );
  final c = ProviderContainer(
    overrides: [
      quizDetailProvider(detail.id).overrideWith((ref) async => detail),
      quizRepositoryProvider.overrideWithValue(quizzes),
      progressVersionProvider.overrideWith(_Version.new),
      revealHoldPolicyProvider.overrideWithValue(_short),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

/// A repository whose check call answers with [result], or fails when there is none.
_Repo _checking(CheckResult? result) {
  final repo = _Repo();
  final call = when(
    () => repo.check(
      any(),
      version: any(named: 'version'),
      itemId: any(named: 'itemId'),
      payload: any(named: 'payload'),
      modeId: any(named: 'modeId'),
    ),
  );
  if (result == null) {
    call.thenThrow(StateError('offline'));
  } else {
    call.thenAnswer((_) async => result);
  }
  return repo;
}

Future<void> _wait([int ms = 120]) => Future<void>.delayed(Duration(milliseconds: ms));

AnswerPayload _wrong(Map<String, dynamic> fx) {
  final input = fx['input'] as Map;
  return switch (input['kind']) {
    'mcq' => OptionAnswer(
      (input['options'] as List)
          .map((o) => (o as Map)['id'] as String)
          .firstWhere((o) => o != input['correctOptionId']),
    ),
    'true_false' => TrueFalseAnswer(!(input['correct'] as bool)),
    _ => throw StateError('unsupported ${input['kind']}'),
  };
}

AnswerPayload _right(Map<String, dynamic> fx) {
  final input = fx['input'] as Map;
  return switch (input['kind']) {
    'mcq' => OptionAnswer(input['correctOptionId'] as String),
    'true_false' => TrueFalseAnswer(input['correct'] as bool),
    _ => throw StateError('unsupported ${input['kind']}'),
  };
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('an answered question stays until the player moves on, then the next gets a fresh '
      'clock', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final s0 = c.read(playSessionProvider(args));
    final first = s0.items.first;
    final second = s0.items[1];
    final before = DateTime.now();
    expect(n.answer(first.id, _wrong(answers[first.id]!)), isFalse);
    var s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isTrue);
    expect(s.awaitingNext, isTrue);
    expect(s.nextEndsPlay, isFalse);
    expect(s.canAnswer, isFalse);
    expect(s.currentIndex, 0);
    expect(s.lastAnsweredId, first.id);
    expect(s.clockFrozenAt, isNotNull);
    expect(n.answer(second.id, _right(answers[second.id]!)), isNull);
    expect(c.read(playSessionProvider(args)).isAnswered(second.id), isFalse);
    // Nothing moves by itself, however long the player reads.
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isTrue);
    expect(s.currentIndex, 0);
    expect(s.deadline, s0.deadline);
    n.nextItem();
    s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.awaitingNext, isFalse);
    expect(s.clockFrozenAt, isNull);
    expect(s.currentIndex, 1);
    expect(s.itemShownAt!.isAfter(before.add(const Duration(milliseconds: 100))), isTrue);
    expect(s.deadline!.isAfter(s0.deadline!), isTrue, reason: 'a fresh per-item deadline');
    expect(n.answer(second.id, _right(answers[second.id]!)), isTrue);
  });

  test('the wait takes nothing from a quiz clock and stays out of the play time', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final s0 = c.read(playSessionProvider(args));
    final first = s0.items.first;
    n.answer(first.id, _right(answers[first.id]!));
    expect(c.read(playSessionProvider(args)).clockFrozenAt, isNotNull);
    await _wait(400);
    // A clock that stands still cannot run out.
    n.onTimeUp();
    expect(c.read(playSessionProvider(args)).isRunning, isTrue);
    n.nextItem();
    final s = c.read(playSessionProvider(args));
    expect(s.heldMs, greaterThanOrEqualTo(380));
    expect(
      s.deadline!.difference(s0.deadline!).inMilliseconds,
      s.heldMs,
      reason: 'the clock gets the wait back',
    );
    n.giveUp();
    expect(n.buildRequest().durationMs, lessThan(s.heldMs), reason: 'reading is not playing');
  });

  test('the right answer is known locally as soon as a pick lands', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    for (final item in c.read(playSessionProvider(args)).items) {
      final fx = answers[item.id]!;
      final input = fx['input'] as Map;
      n.answer(item.id, _wrong(fx));
      final reveal = c.read(playSessionProvider(args)).answers[item.id]!.reveal;
      switch (input['kind']) {
        case 'mcq':
          expect(reveal?.optionId, input['correctOptionId']);
        case 'true_false':
          expect(reveal?.value, input['correct']);
      }
      n.nextItem();
    }
  });

  test('the last answer waits too, and moving on from it ends the play', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final items = c.read(playSessionProvider(args)).items;
    for (final item in items.take(items.length - 1)) {
      n.answer(item.id, _right(answers[item.id]!));
      n.nextItem();
    }
    n.answer(items.last.id, _right(answers[items.last.id]!));
    await _wait();
    var s = c.read(playSessionProvider(args));
    expect(s.allAnswered, isTrue);
    expect(s.isRunning, isTrue, reason: 'still on the last verdict');
    expect(s.awaitingNext, isTrue);
    expect(s.nextEndsPlay, isTrue);
    n.nextItem();
    s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.completed);
    expect(s.awaitingNext, isFalse);
  });

  test('giving up during the wait ends the play and counts the wait out', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    await _wait(60);
    n.giveUp();
    var s = c.read(playSessionProvider(args));
    expect(s.stopReason, StopReason.gaveUp);
    expect(s.isRevealing, isFalse);
    expect(s.heldMs, greaterThanOrEqualTo(50));
    n.nextItem();
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.stopReason, StopReason.gaveUp);
    expect(s.currentIndex, 0);
  });

  test('a question that ran out of time shows its answer and waits', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.onTimeUp();
    var s = c.read(playSessionProvider(args));
    expect(s.answers[first.id]!.correct, isFalse);
    expect(s.awaitingNext, isTrue);
    final input = answers[first.id]!['input'] as Map;
    if (input['kind'] == 'mcq') {
      expect(s.answers[first.id]!.reveal?.optionId, input['correctOptionId']);
    }
    // The ring is frozen on the lost question: it cannot run out a second time.
    n.onTimeUp();
    s = c.read(playSessionProvider(args));
    expect(s.currentIndex, 0);
    expect(s.answers.length, 1);
    n.nextItem();
    expect(c.read(playSessionProvider(args)).currentIndex, 1);
  });

  group('time runs out on what the player typed or set', () {
    test('a typed guess not sent counts as the answer, a miss that shows what was typed', () async {
      final detail = fixtureDetail(
        'classic-1',
        layout: 'paged',
        modes: [officialMode('speed-run')],
      );
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      n
        ..setPendingText('nowhere town')
        ..onTimeUp();
      final s = c.read(playSessionProvider(args));
      expect(s.answers[first.id]!.payload.toJson(), const TextAnswer('nowhere town').toJson());
      expect(s.answers[first.id]!.correct, isFalse);
      expect(s.awaitingNext, isTrue);
      expect(n.buildRequest().answers.map((a) => a.itemId), contains(first.id));
    });

    test('a right answer still in the box when time runs out is right', () async {
      final detail = fixtureDetail(
        'classic-1',
        layout: 'paged',
        modes: [officialMode('speed-run')],
      );
      final answers = fixtureAnswers('classic-1');
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      final canonical = (answers[first.id]!['answer'] as Map)['canonical'] as String;
      n
        ..setPendingText(canonical)
        ..onTimeUp();
      expect(c.read(playSessionProvider(args)).answers[first.id]!.correct, isTrue);
    });

    test('a choice typed and not sent is the pick', () async {
      final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
      final answers = fixtureAnswers('mcq-1');
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      expect(typableChoices(first), isTrue);
      final right = (answers[first.id]!['input'] as Map)['correctOptionId'] as String;
      final text = first.input.options!.firstWhere((o) => o.id == right).text!;
      n
        ..setPendingText(text)
        ..onTimeUp();
      final a = c.read(playSessionProvider(args)).answers[first.id]!;
      expect(a.payload.toJson(), OptionAnswer(right).toJson());
      expect(a.correct, isTrue);
    });

    test('with nothing typed the question is lost as before', () async {
      final detail = fixtureDetail(
        'classic-1',
        layout: 'paged',
        modes: [officialMode('speed-run')],
      );
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      n
        ..setPendingText('half')
        ..setPendingText('')
        ..onTimeUp();
      expect(
        c.read(playSessionProvider(args)).answers[first.id]!.payload.toJson(),
        const TextAnswer('').toJson(),
      );
    });

    test('what was typed on one question never answers the next', () async {
      final detail = fixtureDetail(
        'classic-1',
        layout: 'paged',
        modes: [officialMode('speed-run')],
      );
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final items = c.read(playSessionProvider(args)).items;
      n
        ..setPendingText('nowhere town')
        ..passItem()
        ..nextItem()
        ..onTimeUp();
      expect(
        c.read(playSessionProvider(args)).answers[items[1].id]!.payload.toJson(),
        const TextAnswer('').toJson(),
      );
    });

    test('a slider moved and not confirmed counts', () async {
      final detail = fixtureDetail(
        'classic-1',
        layout: 'paged',
        modes: [officialMode('speed-run')],
      );
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      n
        ..setPending(first.id, const SliderAnswer(42))
        ..onTimeUp();
      expect(
        c.read(playSessionProvider(args)).answers[first.id]!.payload.toJson(),
        const SliderAnswer(42).toJson(),
      );
    });

    test('one clock for the quiz: the question on screen takes it, then the play ends', () async {
      final detail = fixtureDetail('mcq-1');
      final answers = fixtureAnswers('mcq-1');
      final c = _container(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      final first = c.read(playSessionProvider(args)).items.first;
      final right = (answers[first.id]!['input'] as Map)['correctOptionId'] as String;
      final text = first.input.options!.firstWhere((o) => o.id == right).text!;
      n
        ..setPendingText(text)
        ..onTimeUp();
      final s = c.read(playSessionProvider(args));
      expect(s.isRunning, isFalse);
      expect(s.answers[first.id]!.correct, isTrue);
    });
  });

  test('sudden death waits on the fatal answer, then ends the play', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('sudden-death')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'sudden-death');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    expect(n.answer(first.id, _wrong(answers[first.id]!)), isFalse);
    await _wait();
    var s = c.read(playSessionProvider(args));
    expect(s.isRunning, isTrue);
    expect(s.awaitingNext, isTrue);
    expect(s.pendingStop, StopReason.suddenDeath);
    expect(s.nextEndsPlay, isTrue);
    expect(s.stopReason, StopReason.none);
    n.nextItem();
    s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.suddenDeath);
    expect(s.pendingStop, StopReason.none);
  });

  test('next moves on only from an answered question, in order', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    n.nextItem();
    expect(c.read(playSessionProvider(args)).currentIndex, 0, reason: 'nothing skips');
    final first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    n.nextItem();
    final s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.currentIndex, 1);
    expect(s.canAnswer, isTrue);
  });

  test('«معرفش» on a typed question waits with its answer like a miss', () async {
    final detail = fixtureDetail('classic-1', layout: 'paged');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.passItem();
    var s = c.read(playSessionProvider(args));
    expect(s.answers[first.id]?.correct, isFalse);
    expect(s.answers[first.id]?.passed, isTrue);
    expect(s.awaitingNext, isTrue);
    expect(s.currentIndex, 0);
    n.passItem();
    expect(c.read(playSessionProvider(args)).answers.length, 1, reason: 'one pass per question');
    n.nextItem();
    s = c.read(playSessionProvider(args));
    expect(s.currentIndex, 1);
    expect(s.canAnswer, isTrue);
  });

  test('a typed question of a paged quiz waits as well', () async {
    final detail = fixtureDetail('classic-1', layout: 'paged');
    final answers = fixtureAnswers('classic-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    final canonical = (answers[first.id]!['answer'] as Map)['canonical'] as String;
    expect(n.answerTyped(canonical), first.id);
    var s = c.read(playSessionProvider(args));
    expect(s.awaitingNext, isTrue);
    expect(s.currentIndex, 0);
    n.nextItem();
    s = c.read(playSessionProvider(args));
    expect(s.currentIndex, 1);
    expect(s.canAnswer, isTrue);
  });

  test('the fact comes with the answer, and the verdict the keys gave stands', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    // A server that disagrees on everything but the fact.
    final repo = _checking(
      const CheckResult(
        closeness: 0.3,
        reveal: Reveal(optionId: 'not-this-one'),
        explanation: '  القاهرة عاصمة مصر من سنة 969.  ',
      ),
    );
    final c = _container(detail, repo: repo);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    final fx = answers[first.id]!;
    final payload = _right(fx);
    expect(n.answer(first.id, payload), isTrue);
    final local = c.read(playSessionProvider(args)).answers[first.id]!;
    expect(local.explanation, isNull);
    await _wait(20);
    final s = c.read(playSessionProvider(args));
    final a = s.answers[first.id]!;
    expect(a.explanation, 'القاهرة عاصمة مصر من سنة 969.');
    expect(a.correct, isTrue);
    expect(a.closeness, isNull);
    expect(a.reveal, local.reveal);
    expect(a.points, local.points);
    expect(s.localScore, greaterThan(0));
    expect(s.awaitingNext, isTrue, reason: 'the fact does not move the play on');
    final sent = verify(
      () => repo.check(
        detail.id,
        version: 1,
        itemId: first.id,
        payload: captureAny(named: 'payload'),
        modeId: 'classic',
      ),
    )..called(1);
    expect((sent.captured.single as AnswerPayload).toJson(), payload.toJson());
  });

  test('a typed question that was missed learns its answer from the server', () async {
    final detail = fixtureDetail('classic-1', layout: 'paged', modes: [officialMode('speed-run')]);
    final repo = _checking(const CheckResult(reveal: Reveal(text: 'القاهرة')));
    final c = _container(detail, repo: repo);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.onTimeUp();
    expect(c.read(playSessionProvider(args)).answers[first.id]!.reveal, isNull);
    await _wait(20);
    final a = c.read(playSessionProvider(args)).answers[first.id]!;
    expect(a.correct, isFalse);
    expect(a.reveal?.text, 'القاهرة');
    expect(a.explanation, isNull);
  });

  test('a check that fails leaves the answer as it was', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail, repo: _checking(null));
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    final local = c.read(playSessionProvider(args)).answers[first.id];
    await _wait(20);
    final s = c.read(playSessionProvider(args));
    expect(s.answers[first.id], local);
    expect(s.awaitingNext, isTrue);
    n.nextItem();
    expect(c.read(playSessionProvider(args)).currentIndex, 1);
  });

  test('a map prompt has no next button: it holds for a beat and moves on', () async {
    final detail = fixtureDetail('map-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final d0 = c.read(playSessionProvider(args)).deadline;
    expect(n.answerRegion('SA'), isFalse);
    var s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isTrue);
    expect(s.awaitingNext, isFalse);
    expect(s.clockFrozenAt, isNull, reason: 'a quiz clock keeps going through a timed hold');
    expect(n.answerRegion('SA'), isNull);
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.openItemIds.first, 'm1');
    expect(s.deadline, d0);
    expect(s.heldMs, 0);
    // A quiz clock that runs out during such a hold ends the play.
    expect(n.answerRegion('SA'), isTrue);
    expect(c.read(playSessionProvider(args)).isRevealing, isTrue);
    n.onTimeUp();
    s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.timeUp);
  });

  test('typed classic rows never hold', () async {
    final detail = fixtureDetail('classic-1');
    final answers = fixtureAnswers('classic-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = answers.values.first;
    expect(n.answerTyped((first['answer'] as Map)['canonical'] as String), first['id']);
    final s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.canAnswer, isTrue);
  });

  test('streak milestones are the highest threshold just crossed', () {
    expect(streakMilestone(2, 3), 3);
    expect(streakMilestone(4, 5), 5);
    expect(streakMilestone(0, 6), 5);
    expect(streakMilestone(9, 10), 10);
    expect(streakMilestone(3, 4), isNull);
    expect(streakMilestone(5, 3), isNull);
  });
}
