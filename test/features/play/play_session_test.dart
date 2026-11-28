import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/renderers/map_board.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';

class _FakeQuizRepository extends Mock implements QuizRepository;

class _FakeProgressVersion extends ProgressVersion {
  @override
  int build() => 0;
}

class _FakeRequest extends Fake implements PlayRequest;

ProviderContainer containerFor(
  QuizDetail detail, {
  QuizRepository? fakeRepo,
  RevealHoldPolicy hold = RevealHoldPolicy.none,
}) {
  registerFallbackValue(_FakeRequest());
  final repo = fakeRepo ?? _FakeQuizRepository();
  when(() => repo.submitPlay(any(), any())).thenAnswer(
    (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
  );
  final c = ProviderContainer(
    overrides: [
      quizDetailProvider(detail.id).overrideWith((ref) async => detail),
      quizRepositoryProvider.overrideWithValue(repo),
      progressVersionProvider.overrideWith(_FakeProgressVersion.new),
      // No hold unless asked: the engine takes today's synchronous path.
      revealHoldPolicyProvider.overrideWithValue(hold),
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

  test(
    'a CLASSIC quiz of questions asks one at a time; next skips and the skipped one returns',
    () async {
      final detail = fixtureDetail('classic-1', layout: 'paged');
      final answers = fixtureAnswers('classic-1');
      String canonical(String id) => (answers[id]!['answer'] as Map)['canonical'] as String;
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      await ready(c, args);
      final n = c.read(playSessionProvider(args).notifier)..start();
      PlaySessionState s() => c.read(playSessionProvider(args));
      expect(s().isPaged, isTrue);
      final ids = s().items.map((i) => i.id).toList();
      expect(s().currentIndex, 0);

      // The second question's answer does nothing while the first is shown.
      expect(n.answerTyped(canonical(ids[1])), isNull);
      n.nextItem();
      expect(s().currentIndex, 1);
      expect(n.answerTyped(canonical(ids[1])), ids[1]);
      expect(s().currentIndex, 2, reason: 'a hit moves on by itself');

      // Answer the rest; the skipped first question comes back last.
      for (final id in ids.skip(2)) {
        expect(n.answerTyped(canonical(id)), id);
      }
      expect(s().currentIndex, 0);
      n.nextItem();
      expect(s().currentIndex, 0, reason: 'nothing else is open');
      expect(n.answerTyped(canonical(ids[0])), ids[0]);
      expect(s().allAnswered, isTrue);
    },
  );

  test('a CLASSIC list without a layout stays a list: any open row takes the answer', () async {
    final detail = fixtureDetail('classic-1');
    final answers = fixtureAnswers('classic-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    expect(c.read(playSessionProvider(args)).isPaged, isFalse);
    final last = answers.keys.last;
    expect(n.answerTyped((answers[last]!['answer'] as Map)['canonical'] as String), last);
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

  test('map-1: a wrong tap reveals the country the prompt wanted; the marks follow', () async {
    final detail = fixtureDetail('map-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    expect(n.answerRegion('SA'), isFalse);
    var s = c.read(playSessionProvider(args));
    expect(s.answers['m0']?.reveal?.regionId, 'EG');
    expect(s.openItemIds.first, 'm1');
    // Only through the hold do the wrong tap and the right country show.
    expect(regionMarksOf(s), isEmpty);
    expect(regionMarksOf(s.copyWith(phase: PlayPhase.reveal)), {'SA': false, 'EG': true});
    // The country stays available for its own prompt.
    expect(n.answerRegion('SA'), isTrue);
    s = c.read(playSessionProvider(args));
    expect(regionMarksOf(s), {'SA': true});
  });

  test('map-5: a pin answer waits for the server, then takes its verdict and reveal', () async {
    final detail = fixtureDetail('map-5');
    final repo = _FakeQuizRepository();
    registerFallbackValue(const RegionAnswer('fallback'));
    when(
      () => repo.check(
        any(),
        version: any(named: 'version'),
        itemId: any(named: 'itemId'),
        payload: any(named: 'payload'),
        modeId: any(named: 'modeId'),
      ),
    ).thenAnswer(
      (_) async => const CheckResult(
        isCorrect: true,
        closeness: 1,
        reveal: Reveal(point: {'lat': 30.0444, 'lng': 31.2357}),
      ),
    );
    final c = containerFor(detail, fakeRepo: repo);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    // Free order: the regions come first, then the pin prompt is the open one.
    expect(n.answerRegion('FR'), isTrue);
    expect(n.answerRegion('BR'), isTrue);
    expect(c.read(playSessionProvider(args)).openItemIds.first, 'p-cairo');
    expect(n.answerPoint(30, 31.2), isNull);
    var a = c.read(playSessionProvider(args)).answers['p-cairo']!;
    expect(a.payload, isA<PointAnswer>());
    expect(a.correct, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    a = c.read(playSessionProvider(args)).answers['p-cairo']!;
    expect(a.correct, isTrue);
    expect(a.reveal?.lat, closeTo(30.0444, 1e-9));
    expect(a.reveal?.pointText, '📍 30.04, 31.24');
    verify(
      () => repo.check(
        detail.id,
        version: 1,
        itemId: 'p-cairo',
        payload: any(named: 'payload'),
        modeId: 'classic',
      ),
    ).called(1);
  });

  group('difficulty levels', () {
    test('EASY minefield gives three lives and the request names the level', () async {
      final detail = fixtureDetail('mcq-1', modes: [officialMode('minefield')]);
      final c = containerFor(detail);
      final args = PlayArgs(
        quizId: detail.id,
        modeRef: 'minefield',
        difficulty: PlayDifficulty.easy,
      );
      final s = await ready(c, args);
      expect(s.difficulty, DifficultyLevel.easy);
      expect(s.livesLeft, 3);
      expect(s.rules.minefield.lives, 3);
      expect(s.rules.scoring.basePoints, 800);
      expect(s.rules.timer.seconds, 450);
      c.read(playSessionProvider(args).notifier).start();
      final req = c.read(playSessionProvider(args).notifier).buildRequest();
      expect(req.difficulty, 'EASY');
      expect(req.toJson()['difficulty'], 'EASY');
    });

    test('HARD sudden-death shortens the item timer and drops hints', () async {
      final detail = fixtureDetail('mcq-1', modes: [officialMode('sudden-death')]);
      final c = containerFor(detail);
      final args = PlayArgs(
        quizId: detail.id,
        modeRef: 'sudden-death',
        difficulty: PlayDifficulty.hard,
      );
      final s = await ready(c, args);
      expect(s.perItemTimeMs, 7000);
      expect(s.hintsAllowed, isFalse);
      expect(s.rules.scoring.basePoints, 1300);
      expect(s.rules.suddenDeath, isTrue);
    });

    test('MEDIUM is the mode as written and sends no level', () async {
      final detail = fixtureDetail('mcq-1');
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      final s = await ready(c, args);
      expect(s.difficulty, DifficultyLevel.medium);
      expect(s.rules.toJson(), officialMode('classic').parsed.toJson());
      final req = c.read(playSessionProvider(args).notifier).buildRequest();
      expect(req.toJson()['difficulty'], 'MEDIUM');
    });

    test('RANDOM draws one level for the whole play', () async {
      final detail = fixtureDetail('mcq-1');
      final c = containerFor(detail);
      final args = PlayArgs(
        quizId: detail.id,
        modeRef: 'classic',
        difficulty: PlayDifficulty.random,
      );
      final s = await ready(c, args);
      expect(s.difficulty, isNotNull);
      expect(DifficultyLevel.values, contains(s.difficulty));
      final req = c.read(playSessionProvider(args).notifier).buildRequest();
      expect(req.difficulty, s.difficulty!.wire);
    });
  });
}
