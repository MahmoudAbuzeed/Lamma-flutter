import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';

class _FakeQuizRepository extends Mock implements QuizRepository;

class _FakeProgressVersion extends ProgressVersion {
  @override
  int build() => 0;
}

class _FakeRequest extends Fake implements PlayRequest;

ProviderContainer containerFor(QuizDetail detail) {
  registerFallbackValue(_FakeRequest());
  final repo = _FakeQuizRepository();
  when(() => repo.submitPlay(any(), any())).thenAnswer(
    (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
  );
  final c = ProviderContainer(
    overrides: [
      quizDetailProvider(detail.id).overrideWith((ref) async => detail),
      quizRepositoryProvider.overrideWithValue(repo),
      progressVersionProvider.overrideWith(_FakeProgressVersion.new),
      // No hold: the engine takes today's synchronous path.
      revealHoldPolicyProvider.overrideWithValue(RevealHoldPolicy.none),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

Future<PlaySessionState> ready(ProviderContainer c, PlayArgs args) async {
  final sub = c.listen(playSessionProvider(args), (_, _) {});
  addTearDown(sub.close);
  for (var i = 0; i < 50 && c.read(playSessionProvider(args)).status == PlayStatus.loading; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  final s = c.read(playSessionProvider(args));
  expect(s.status, PlayStatus.ready, reason: 'error: ${s.error}');
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'classic-1: typed answers hit by canonical and alias, score mirrors the server formula',
    () async {
      final detail = fixtureDetail('classic-1');
      final answers = fixtureAnswers('classic-1');
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      expect(c.read(playSessionProvider(args)).isRunning, isTrue);

      // Miss, then canonical hit.
      expect(n.answerTyped('xyz'), isNull);
      final first = answers.values.first;
      final hitId = n.answerTyped((first['answer'] as Map)['canonical'] as String);
      expect(hitId, first['id']);
      expect(c.read(playSessionProvider(args)).answers[hitId]!.correct, isTrue);
      // A second hit on the same item is ignored (already answered).
      expect(n.answerTyped((first['answer'] as Map)['canonical'] as String), isNull);

      // Every remaining item by alias when it has one, else canonical.
      for (final item in answers.values.skip(1)) {
        final a = item['answer'] as Map;
        final aliases = (a['aliases'] as List?)?.cast<String>() ?? const [];
        final text = aliases.isNotEmpty ? aliases.first : a['canonical'] as String;
        expect(n.answerTyped(text), item['id'], reason: 'text "$text" should answer ${item['id']}');
      }
      final s = c.read(playSessionProvider(args));
      expect(s.allAnswered, isTrue);
      expect(s.correctCount, answers.length);
      expect(s.status, isNot(PlayStatus.running));
      // Quiz timer: no speed bonus; streak bonus from the fourth correct item.
      expect(s.localScore, greaterThan(1000 * answers.length));
      final request = n.buildRequest();
      expect(request.answers.length, answers.length);
      expect(request.finished, isTrue);
      expect(request.toJson()['context'], 'SOLO');
    },
  );

  test('minefield: a wrong explicit submit costs the only life and stops the play', () async {
    final detail = fixtureDetail('classic-1', modes: [officialMode('minefield')]);
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'minefield');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    expect(c.read(playSessionProvider(args)).livesLeft, 1);
    n.submitTypedMiss('nope');
    final s = c.read(playSessionProvider(args));
    expect(s.livesLeft, 0);
    expect(s.stopReason, StopReason.eliminated);
    expect(s.isRunning, isFalse);
  });

  test('forced order only accepts the current item', () async {
    final detail = fixtureDetail('classic-1', modes: [officialMode('forced-order')]);
    final answers = fixtureAnswers('classic-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'forced-order');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final ids = answers.keys.toList();
    final second = (answers[ids[1]]!['answer'] as Map)['canonical'] as String;
    expect(n.answerTyped(second), isNull, reason: 'second item is locked while the first is open');
    final firstText = (answers[ids[0]]!['answer'] as Map)['canonical'] as String;
    expect(n.answerTyped(firstText), ids[0]);
    expect(c.read(playSessionProvider(args)).currentIndex, 1);
    expect(n.answerTyped(second), ids[1]);
  });

  test('mcq-1: option and true/false checks resolve locally', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    for (final item in answers.values) {
      final input = item['input'] as Map;
      final id = item['id'] as String;
      switch (input['kind']) {
        case 'mcq':
          final wrong = (input['options'] as List)
              .map((o) => (o as Map)['id'] as String)
              .firstWhere((o) => o != input['correctOptionId']);
          // A wrong pick records the item as wrong; a second pick is refused.
          expect(n.answer(id, OptionAnswer(wrong)), isFalse);
          expect(n.answer(id, OptionAnswer(input['correctOptionId'] as String)), isNull);
        case 'true_false':
          expect(n.answer(id, TrueFalseAnswer(input['correct'] as bool)), isTrue);
      }
    }
    final s = c.read(playSessionProvider(args));
    expect(s.allAnswered, isTrue);
  });

  test('orderup-1 and sortable-1: whole-document payloads score every item', () async {
    for (final (name, build) in [
      (
        'orderup-1',
        (Map<String, Map<String, dynamic>> a) {
          final sorted = a.values.toList()
            ..sort((x, y) => (x['orderIndex'] as int).compareTo(y['orderIndex'] as int));
          return OrderAnswer(sorted.map((e) => e['id'] as String).toList());
        },
      ),
      (
        'sortable-1',
        (Map<String, Map<String, dynamic>> a) =>
            BucketsAnswer({for (final e in a.values) e['id'] as String: e['bucketId'] as String}),
      ),
    ]) {
      final detail = fixtureDetail(name);
      final answers = fixtureAnswers(name);
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      n.answerAll(build(answers));
      final s = c.read(playSessionProvider(args));
      expect(s.correctCount, answers.length, reason: name);
      expect(s.status, isNot(PlayStatus.running));
      final req = n.buildRequest();
      expect(req.answers.length, answers.length);
      expect(
        req.answers.map((a) => jsonEncode(a.payload.toJson())).toSet().length,
        1,
        reason: 'one shared payload',
      );
    }
  });
}
