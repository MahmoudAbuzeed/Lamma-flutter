import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';

import '../../helpers/fixtures.dart';
import 'play_session_test.dart' show containerFor, ready;

/// Cases where the local scorer once disagreed with the server (found by the
/// live suite in test_live/modes_test.dart).
void main() {
  test('wager mode: an unanswered item costs the minimum bet at the end', () async {
    final detail = fixtureDetail('classic-1', modes: [officialMode('wager-party')]);
    final answers = fixtureAnswers('classic-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'wager-party');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final ids = answers.keys.toList();
    // Answer everything but the second item, betting the minimum each time.
    for (final id in ids) {
      if (id == ids[1]) continue;
      n
        ..placeWager(100)
        ..answerTyped((answers[id]!['answer'] as Map)['canonical'] as String);
    }
    expect(c.read(playSessionProvider(args)).localScore, 500);
    n.giveUp();
    // The server scores the skipped item as a miss with the minimum bet.
    expect(c.read(playSessionProvider(args)).localScore, 400);
  });

  test('bingo results and live bingo events carry lines as a count', () {
    final result = BingoResult.fromJson({
      'size': 3,
      'cells': ['a', 'b'],
      'marked': ['a'],
      'lines': 1,
      'bingoAtItem': 3,
      'bonus': 3000,
    });
    expect(result.lines, 1);
    final card = LiveBingoCard.fromJson({
      'matchId': 'm',
      'size': 3,
      'cells': ['a', 'b', 'c'],
      'marked': <String>[],
      'lines': 0,
      'serverNow': 0,
    });
    expect(card.lines, 0);
  });

  test('a finished play scores unanswered items without changing the answered ones', () async {
    final detail = fixtureDetail('mcq-1');
    final answers = fixtureAnswers('mcq-1');
    final c = containerFor(detail);
    final args = PlayArgs(quizId: detail.id, modeRef: 'classic');
    await ready(c, args);
    final n = c.read(playSessionProvider(args).notifier)..start();
    final first = answers.values.first;
    final input = first['input'] as Map;
    n.answer(first['id'] as String, OptionAnswer(input['correctOptionId'] as String));
    final before = c.read(playSessionProvider(args)).localScore;
    n.giveUp();
    // No wrong-answer penalty in the classic mode: unanswered items add nothing.
    expect(c.read(playSessionProvider(args)).localScore, before);
    expect(c.read(playSessionProvider(args)).status, isNot(PlayStatus.running));
  });
}
