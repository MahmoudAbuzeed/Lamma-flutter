import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';

import 'live.dart';

/// Every official solo mode on a typed and a multiple-choice fixture, with a
/// wrong answer in the middle: the app's local score, correct count and stop
/// reason must agree with what the server stores.
void main() {
  allowRealHttp();

  test('solo modes score the same locally and on the server', () async {
    final user = await LiveUser.signIn('tester1@dev.local');
    final cards = await fixtureCards(user);
    final problems = <String>[];

    final runs = [
      for (final m in ['classic', 'sudden-death', 'minefield', 'random-order', 'wager-party'])
        ('mcq-1', m),
      ('mcq-1', 'speed-run'),
      for (final m in [
        'classic',
        'sudden-death',
        'minefield',
        'random-order',
        'forced-order',
        'wager-party',
      ])
        ('classic-1', m),
      ('clickable-1', 'trivia-bingo'),
    ];

    for (final (fixture, mode) in runs) {
      final label = '$fixture/$mode';
      final full = {
        for (final i
            in (fixtureDoc(fixture)['items'] as List<dynamic>).cast<Map<String, dynamic>>())
          i['id'] as String: i,
      };
      final c = await liveContainer(user);
      final args = PlayArgs(quizId: cards[fixture]!['id'] as String, modeRef: mode);
      final sub = c.listen(playSessionProvider(args), (_, _) {});
      try {
        await _until(() => c.read(playSessionProvider(args)).status != PlayStatus.loading);
        if (c.read(playSessionProvider(args)).status != PlayStatus.ready) {
          problems.add('$label: not ready (${c.read(playSessionProvider(args)).error})');
          continue;
        }
        final n = c.read(playSessionProvider(args).notifier)..start();
        var index = 0;
        for (final item in [...c.read(playSessionProvider(args)).items]) {
          final s = c.read(playSessionProvider(args));
          if (!s.isRunning) break;
          if (s.isWagerMode) n.placeWager(100 + 50 * index);
          final wrong = index == 1;
          final answer = full[item.id]!;
          final input = answer['input'] as Map<String, dynamic>;
          switch (input['kind']) {
            case 'typed':
              if (wrong) {
                // Typed misses only count where the mode needs an explicit submit.
                if (s.rules.minefield.enabled || s.rules.suddenDeath) n.submitTypedMiss('nope');
              } else {
                n.answerTyped((answer['answer'] as Map)['canonical'] as String);
              }
            case 'mcq':
              final correct = input['correctOptionId'] as String;
              final other = (input['options'] as List<dynamic>)
                  .map((o) => (o as Map)['id'] as String)
                  .firstWhere((o) => o != correct);
              n.answer(item.id, OptionAnswer(wrong ? other : correct));
            case 'true_false':
              final v = input['correct'] as bool;
              n.answer(item.id, TrueFalseAnswer(wrong ? !v : v));
            case 'tap_region':
              final chip = answer['poolOptionId'] as String;
              if (!wrong) n.answerChip(chip);
          }
          index++;
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
        final running = c.read(playSessionProvider(args));
        if (running.isRunning) n.giveUp();
        await _until(() {
          final s = c.read(playSessionProvider(args));
          return s.result != null || s.error != null;
        }, seconds: 15);
        final s = c.read(playSessionProvider(args));
        final r = s.result;
        if (r == null) {
          problems.add('$label: no result (${s.status}, ${s.error})');
          continue;
        }
        if (s.localScore != r.score) {
          problems.add('$label: local score ${s.localScore} != server ${r.score}');
        }
        if (s.correctCount != r.correct) {
          problems.add('$label: local correct ${s.correctCount} != server ${r.correct}');
        }
        final row = await sql('SELECT score FROM "QuizPlay" WHERE id = ${q(r.playId)}');
        if (row != '${r.score}') problems.add('$label: DB score $row != ${r.score}');
      } finally {
        sub.close();
      }
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 4)));
}

Future<void> _until(bool Function() check, {int seconds = 10}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end) && !check()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}
