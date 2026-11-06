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

ProviderContainer _container(QuizDetail detail) {
  registerFallbackValue(_FakeRequest());
  final repo = _Repo();
  when(() => repo.submitPlay(any(), any())).thenAnswer(
    (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
  );
  final c = ProviderContainer(
    overrides: [
      quizDetailProvider(detail.id).overrideWith((ref) async => detail),
      quizRepositoryProvider.overrideWithValue(repo),
      progressVersionProvider.overrideWith(_Version.new),
      revealHoldPolicyProvider.overrideWithValue(_short),
    ],
  );
  addTearDown(c.dispose);
  return c;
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

  test('a paged answer holds, refuses input, then moves on with a fresh clock', () async {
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
    expect(s.canAnswer, isFalse);
    expect(s.currentIndex, 0);
    expect(s.lastAnsweredId, first.id);
    expect(s.deadline, s0.deadline, reason: 'the per-item clock stands during the hold');
    expect(n.answer(second.id, _right(answers[second.id]!)), isNull);
    expect(c.read(playSessionProvider(args)).isAnswered(second.id), isFalse);
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.currentIndex, 1);
    expect(s.itemShownAt!.isAfter(before.add(const Duration(milliseconds: 50))), isTrue);
    expect(s.deadline!.isAfter(s0.deadline!), isTrue, reason: 'a fresh per-item deadline');
    expect(n.answer(second.id, _right(answers[second.id]!)), isTrue);
  });

  test('a tap skips the hold at once', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    expect(c.read(playSessionProvider(args)).isRevealing, isTrue);
    n.skipReveal();
    final s = c.read(playSessionProvider(args));
    expect(s.isRevealing, isFalse);
    expect(s.currentIndex, 1);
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
      n.skipReveal();
    }
  });

  test('the last answer is seen before the play finishes', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final items = c.read(playSessionProvider(args)).items;
    for (final item in items.take(items.length - 1)) {
      n.answer(item.id, _right(answers[item.id]!));
      n.skipReveal();
    }
    n.answer(items.last.id, _right(answers[items.last.id]!));
    var s = c.read(playSessionProvider(args));
    expect(s.allAnswered, isTrue);
    expect(s.isRunning, isTrue, reason: 'still on the last verdict');
    expect(s.isRevealing, isTrue);
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.completed);
  });

  test('giving up during the hold ends the play and nothing fires later', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    n.giveUp();
    var s = c.read(playSessionProvider(args));
    expect(s.stopReason, StopReason.gaveUp);
    expect(s.isRevealing, isFalse);
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.stopReason, StopReason.gaveUp);
    expect(s.currentIndex, 0);
  });

  test('time cannot run out on a frozen per-item ring, but a quiz clock can', () async {
    final answers = fixtureAnswers('mcq-1');
    // Per item: ignored during the hold.
    var detail = fixtureDetail('mcq-1', modes: [officialMode('speed-run')]);
    var c = _container(detail);
    var args = PlayArgs(quizId: detail.id, modeRef: 'speed-run');
    await ready(c, args);
    var n = c.read(playSessionProvider(args).notifier)..start();
    var first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    n.onTimeUp();
    expect(c.read(playSessionProvider(args)).isRevealing, isTrue);
    await _wait();
    expect(c.read(playSessionProvider(args)).currentIndex, 1);
    // Quiz clock: the play ends.
    detail = fixtureDetail('mcq-1');
    c = _container(detail);
    args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    n = c.read(playSessionProvider(args).notifier)..start();
    first = c.read(playSessionProvider(args)).items.first;
    n.answer(first.id, _right(answers[first.id]!));
    expect(c.read(playSessionProvider(args)).isRevealing, isTrue);
    n.onTimeUp();
    final s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.timeUp);
  });

  test('sudden death shows the fatal answer before it ends the play', () async {
    final detail = fixtureDetail('mcq-1', modes: [officialMode('sudden-death')]);
    final answers = fixtureAnswers('mcq-1');
    final c = _container(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'sudden-death');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = c.read(playSessionProvider(args)).items.first;
    expect(n.answer(first.id, _wrong(answers[first.id]!)), isFalse);
    var s = c.read(playSessionProvider(args));
    expect(s.isRunning, isTrue);
    expect(s.isRevealing, isTrue);
    expect(s.stopReason, StopReason.none);
    await _wait();
    s = c.read(playSessionProvider(args));
    expect(s.isRunning, isFalse);
    expect(s.stopReason, StopReason.suddenDeath);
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
