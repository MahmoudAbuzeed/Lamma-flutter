import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';

import '../../helpers/fixtures.dart';
import 'play_session_test.dart' show containerFor, ready;

/// A running play of [fixture] under [mode], with the reveal hold [hold].
Future<(ProviderContainer, PlayArgs, PlaySession)> _running(
  String fixture,
  String mode, {
  RevealHoldPolicy hold = RevealHoldPolicy.none,
}) async {
  final detail = fixtureDetail(fixture, modes: [officialMode(mode)]);
  final c = containerFor(detail, hold: hold);
  final args = PlayArgs(quizId: detail.id, modeRef: mode);
  await ready(c, args);
  final n = c.read(playSessionProvider(args).notifier)..start();
  return (c, args, n);
}

AnswerPayload _right(Map<String, dynamic> fx) {
  final input = fx['input'] as Map;
  return OptionAnswer(input['correctOptionId'] as String);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('one clock for the whole quiz', () {
    test('leaving keeps the play off the leaderboard; the play goes on', () async {
      final (c, args, n) = await _running('classic-1', 'classic');
      expect(n.appHidden(), LeftAppCost.unranked);
      var s = c.read(playSessionProvider(args));
      expect(s.leftApp, isTrue);
      expect(s.isRunning, isTrue);
      expect(s.answers, isEmpty);
      // Said once: a second trip out costs nothing new.
      n.appShown();
      expect(n.appHidden(), LeftAppCost.none);
      n.appShown();
      s = c.read(playSessionProvider(args));
      expect(s.awaySince, isNull);
      expect(n.buildRequest().toJson()['leftApp'], isTrue);
    });

    test('a play that stayed on screen sends no flag', () async {
      final (_, _, n) = await _running('classic-1', 'classic');
      expect(n.buildRequest().toJson().containsKey('leftApp'), isFalse);
    });
  });

  group('a per-item timer', () {
    test('leaving takes the open question, as if its time ran out', () async {
      final (c, args, n) = await _running('mcq-1', 'speed-run');
      final first = c.read(playSessionProvider(args)).items.first;
      expect(n.appHidden(), LeftAppCost.questionLost);
      final s = c.read(playSessionProvider(args));
      expect(s.leftApp, isTrue);
      expect(s.answers[first.id]!.correct, isFalse);
      expect(s.currentIndex, 1);
      expect(s.isRunning, isTrue);
      expect(n.buildRequest().toJson()['leftApp'], isTrue);
    });

    test('a question that came up while away gets its full time on return', () async {
      final (c, args, n) = await _running('mcq-1', 'speed-run');
      n.appHidden();
      final shownWhileAway = c.read(playSessionProvider(args)).deadline!;
      await Future<void>.delayed(const Duration(milliseconds: 30));
      n.appShown();
      final s = c.read(playSessionProvider(args));
      expect(s.currentIndex, 1);
      expect(s.deadline!.isAfter(shownWhileAway), isTrue);
      expect(s.awaySince, isNull);
    });

    test('leaving during the reveal costs nothing', () async {
      final fx = fixtureAnswers('mcq-1');
      final (c, args, n) = await _running(
        'mcq-1',
        'speed-run',
        hold: const RevealHoldPolicy(
          paged: Duration(milliseconds: 60),
          quizTimer: Duration(milliseconds: 30),
          fatal: Duration(milliseconds: 60),
        ),
      );
      final first = c.read(playSessionProvider(args)).items.first;
      n.answer(first.id, _right(fx[first.id]!));
      expect(c.read(playSessionProvider(args)).isRevealing, isTrue);
      expect(n.appHidden(), LeftAppCost.none);
      final s = c.read(playSessionProvider(args));
      expect(s.leftApp, isFalse);
      expect(s.answers[first.id]!.correct, isTrue);
    });

    test('a question seen before leaving keeps its clock on return', () async {
      final (c, args, n) = await _running('mcq-1', 'speed-run');
      final before = c.read(playSessionProvider(args));
      // Away and back with nothing open in between (the reveal swallowed it).
      c.read(playSessionProvider(args).notifier).appShown();
      expect(c.read(playSessionProvider(args)).deadline, before.deadline);
    });
  });

  test('outside a running play, leaving costs nothing', () async {
    final detail = fixtureDetail('classic-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier);
    expect(n.appHidden(), LeftAppCost.none);
    n.giveUp();
    n.start();
    n.giveUp();
    expect(n.appHidden(), LeftAppCost.none);
    expect(c.read(playSessionProvider(args)).leftApp, isFalse);
  });

  test('the request carries leftApp only when it is true', () {
    const base = PlayRequest(
      version: 1,
      modeId: 'classic',
      durationMs: 1,
      finished: true,
      answers: [],
    );
    expect(base.toJson().containsKey('leftApp'), isFalse);
    const left = PlayRequest(
      version: 1,
      modeId: 'classic',
      durationMs: 1,
      finished: true,
      answers: [],
      leftApp: true,
    );
    expect(left.toJson()['leftApp'], isTrue);
  });
}
