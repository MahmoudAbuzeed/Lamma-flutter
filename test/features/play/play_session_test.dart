import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/features/dares/data/dares_repository.dart';
import 'package:lamma/features/play/data/play_outbox.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/renderers/map_board.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/bank.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';

class _FakeQuizRepository extends Mock implements QuizRepository;

class _FakeDares extends Mock implements DaresRepository;

class _FakeProgressVersion extends ProgressVersion {
  @override
  int build() => 0;
}

class _FakeRequest extends Fake implements PlayRequest;

/// Reports each send; nothing waits in it.
class _CountingOutbox extends PlayOutbox {
  _CountingOutbox(this._onFlush);

  final void Function() _onFlush;

  @override
  List<PendingPlay> build() => const [];

  @override
  Future<int> flush() async {
    _onFlush();
    return 0;
  }
}

ProviderContainer containerFor(
  QuizDetail detail, {
  QuizRepository? fakeRepo,
  RevealHoldPolicy hold = RevealHoldPolicy.none,
  PlayOutbox? outbox,
  DaresRepository? dares,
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
      playOutboxProvider.overrideWith(() => outbox ?? _CountingOutbox(() {})),
      if (dares != null) daresRepositoryProvider.overrideWithValue(dares),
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
    'a CLASSIC quiz of questions asks one at a time, in order: next never skips, «معرفش» passes',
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

      // The second question's answer does nothing while the first is shown, and next does
      // not move past an open question.
      expect(n.answerTyped(canonical(ids[1])), isNull);
      n.nextItem();
      expect(s().currentIndex, 0);

      // «معرفش» counts the open question as a miss and the play goes on to the next one.
      n.passItem();
      expect(s().answers[ids[0]]!.correct, isFalse);
      expect(s().answers[ids[0]]!.passed, isTrue);
      expect(s().currentIndex, 1);
      for (final id in ids.skip(1)) {
        expect(n.answerTyped(canonical(id)), id);
      }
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

  test('a choice question typed: the right choice answers as it is typed, the send key judges '
      'anything else', () async {
    final detail = fixtureDetail('mcq-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    PlaySessionState s() => c.read(playSessionProvider(args));
    for (var q = 0; q < 5 && !s().allAnswered; q++) {
      final id = s().currentItem!.id;
      switch (id) {
        case 'm1':
          // Nothing is said while typing toward it; «النيل» answers the moment it is typed.
          expect(n.typeChoice('ال'), isNull);
          expect(n.typeChoice('النيل'), 'm1');
          expect(s().answers['m1']!.payload.toJson(), const OptionAnswer('m1o1').toJson());
          expect(s().answers['m1']!.correct, isTrue);
          expect(s().answers['m1']!.typed, 'النيل');
        case 'm2':
          // A wrong choice typed in full is not judged until it is sent.
          expect(n.typeChoice('10'), isNull);
          expect(s().isAnswered('m2'), isFalse);
          expect(n.sendTypedChoice('10'), isFalse);
          expect(s().answers['m2']!.payload.toJson(), const OptionAnswer('m2o1').toJson());
          expect(s().answers['m2']!.reveal?.optionId, 'm2o2');
        case 'm3':
          // Text that names no choice is a miss, with the right one to show.
          expect(n.sendTypedChoice('بكين'), isFalse);
          expect(s().answers['m3']!.payload.toJson(), const TextAnswer('بكين').toJson());
          expect(s().answers['m3']!.typed, 'بكين');
          expect(s().answers['m3']!.reveal?.optionId, 'm3o2');
        case 'm4':
          // True/false is no choice of words: it is only picked.
          expect(n.typeChoice('صح'), isNull);
          expect(n.sendTypedChoice('صح'), isNull);
          expect(n.answer('m4', const TrueFalseAnswer(false)), isTrue);
        case 'm5':
          // Part of a choice answers only once sent.
          expect(n.typeChoice('حسين'), isNull);
          expect(n.sendTypedChoice('   '), isNull);
          expect(n.sendTypedChoice('حسين'), isTrue);
          expect(s().answers['m5']!.payload.toJson(), const OptionAnswer('m5o1').toJson());
      }
    }
    expect(s().allAnswered, isTrue);
    expect(s().correctCount, 3);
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

  group('a topic', () {
    // The quiz page's cached copy: the round `d1` every time it is read.
    QuizDetail round(String drawId) => asTopic(fixtureDetail('mcq-1'), drawId: drawId);

    Future<PlaySessionState> playOnce(ProviderContainer c, PlayArgs args) async {
      await ready(c, args);
      c.read(playSessionProvider(args).notifier)
        ..start()
        ..giveUp();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final s = c.read(playSessionProvider(args));
      return s;
    }

    test('plays the round it was dealt, and only that', () async {
      final detail = round('d1');
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      final s = await ready(c, args);
      // The pool holds 320; the play knows the dealt questions alone.
      expect(detail.card.itemCount, 320);
      expect(s.items, hasLength(detail.doc!.items.length));
      expect(c.read(playedDrawsProvider), isEmpty);
    });

    test('with no round left it is finished, not a broken quiz', () async {
      final detail = asTopic(fixtureDetail('mcq-1'), finished: true);
      final c = containerFor(detail);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      final sub = c.listen(playSessionProvider(args), (_, _) {});
      addTearDown(sub.close);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final s = c.read(playSessionProvider(args));
      expect(s.status, PlayStatus.error);
      expect(s.error, isA<TopicFinished>());
    });

    /// Answers a topic read with [answer], given the level it names.
    void whenAsked(
      _FakeQuizRepository repo,
      String id,
      QuizDetail Function(String? level) answer,
    ) =>
        when(() => repo.detail(id, difficulty: any(named: 'difficulty')))
            .thenAnswer((i) async => answer(i.namedArguments[#difficulty] as String?));

    test('asks for a round of the level picked, and plays it at that level', () async {
      final repo = _FakeQuizRepository();
      final cached = round('mixed');
      whenAsked(repo, cached.id, (level) => round('dealt-$level'));
      final c = containerFor(cached, fakeRepo: repo);
      final args = PlayArgs(quizId: cached.id, modeRef: 'classic', difficulty: PlayDifficulty.hard);
      final s = await ready(c, args);
      expect(s.detail!.bank!.drawId, 'dealt-HARD');
      expect(s.difficulty, DifficultyLevel.hard);
    });

    test('a random level is drawn once: the round and the play share it', () async {
      final repo = _FakeQuizRepository();
      final cached = round('mixed');
      whenAsked(repo, cached.id, (level) => round('dealt-$level'));
      final c = containerFor(cached, fakeRepo: repo);
      final args = PlayArgs(
        quizId: cached.id,
        modeRef: 'classic',
        difficulty: PlayDifficulty.random,
      );
      final s = await ready(c, args);
      expect(s.detail!.bank!.drawId, 'dealt-${s.difficulty!.wire}');
    });

    test('a round already played is not played again: the next one is fetched', () async {
      final repo = _FakeQuizRepository();
      final cached = round('d1');
      var next = 'd1';
      whenAsked(repo, cached.id, (_) => round(next));
      final c = containerFor(cached, fakeRepo: repo);
      final args = PlayArgs(quizId: cached.id, modeRef: 'classic');
      final first = await playOnce(c, args);
      expect(first.detail!.bank!.drawId, 'd1');
      expect(c.read(playedDrawsProvider), {'d1'});

      next = 'd2';
      c.invalidate(playSessionProvider(args));
      final second = await ready(c, args);
      expect(second.detail!.bank!.drawId, 'd2');
    });

    test('while its play waits to be sent, the outbox goes first', () async {
      final repo = _FakeQuizRepository();
      var flushes = 0;
      final outbox = _CountingOutbox(() => flushes++);
      final cached = round('d1');
      // The server keeps `d1` open until the queued play lands.
      whenAsked(repo, cached.id, (_) => round(flushes == 0 ? 'd1' : 'd2'));
      final c = containerFor(cached, fakeRepo: repo, outbox: outbox);
      final args = PlayArgs(quizId: cached.id, modeRef: 'classic');
      await playOnce(c, args);
      c.invalidate(playSessionProvider(args));
      final second = await ready(c, args);
      expect(flushes, 1);
      expect(second.detail!.bank!.drawId, 'd2');
    });

    test('offline, the same round plays again', () async {
      final repo = _FakeQuizRepository();
      final cached = round('d1');
      when(() => repo.detail(cached.id, difficulty: any(named: 'difficulty')))
          .thenThrow(const ApiNetworkError());
      final c = containerFor(cached, fakeRepo: repo);
      final args = PlayArgs(quizId: cached.id, modeRef: 'classic');
      await playOnce(c, args);
      c.invalidate(playSessionProvider(args));
      final second = await ready(c, args);
      expect(second.detail!.bank!.drawId, 'd1');
    });

    test('a dare plays the round it was made on, and its play names it', () async {
      final repo = _FakeQuizRepository();
      final dares = _FakeDares();
      final own = round('d1');
      // The questions of a dare come with no round of the player's own.
      final sent = QuizDetail(card: own.card, doc: own.doc, modes: own.modes);
      when(() => dares.round('ABCD2345')).thenAnswer((_) async => sent);
      final c = containerFor(own, fakeRepo: repo, dares: dares);
      final args = PlayArgs(quizId: own.id, modeRef: 'classic', dare: 'ABCD2345');
      await playOnce(c, args);
      verify(() => dares.round('ABCD2345')).called(1);
      final sentPlay = verify(() => repo.submitPlay(any(), captureAny())).captured.single;
      expect((sentPlay as PlayRequest).toJson(), containsPair('dare', 'ABCD2345'));
      // The player's own round of the topic is still theirs to play.
      expect(c.read(playedDrawsProvider), isEmpty);
    });

    test('an ordinary play names no dare', () async {
      final repo = _FakeQuizRepository();
      final detail = fixtureDetail('mcq-1');
      final c = containerFor(detail, fakeRepo: repo);
      await playOnce(c, PlayArgs(quizId: detail.id, modeRef: 'classic'));
      final play = verify(() => repo.submitPlay(any(), captureAny())).captured.single;
      expect((play as PlayRequest).toJson(), isNot(contains('dare')));
    });

    test('an ordinary quiz never asks again', () async {
      final repo = _FakeQuizRepository();
      final detail = fixtureDetail('mcq-1');
      final c = containerFor(detail, fakeRepo: repo);
      final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
      await playOnce(c, args);
      c.invalidate(playSessionProvider(args));
      await ready(c, args);
      expect(c.read(playedDrawsProvider), isEmpty);
      verifyNever(() => repo.detail(any(), difficulty: any(named: 'difficulty')));
    });
  });
}
