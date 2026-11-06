import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';

import 'live.dart';

/// Plays every golden fixture through the app's play engine against the live
/// server with all-correct answers, then checks the server's result, score
/// parity with the local scorer, and the stored play row.
void main() {
  allowRealHttp();

  test('every fixture plays end to end with server/local parity', () async {
    final user = await LiveUser.signIn('tester1@dev.local');
    final cards = await fixtureCards(user);
    expect(cards.length, greaterThanOrEqualTo(45), reason: 'seeded fixtures: ${cards.length}');
    final problems = <String>[];

    for (final name in cards.keys.toList()..sort()) {
      final card = cards[name]!;
      final doc = fixtureDoc(name);
      final full = {
        for (final i in (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>())
          i['id'] as String: i,
      };
      final c = await liveContainer(user);
      final args = PlayArgs(quizId: card['id'] as String, modeRef: 'classic');
      final sub = c.listen(playSessionProvider(args), (_, _) {});
      try {
        await _waitFor(c, args, (s) => s.status != PlayStatus.loading);
        var s = c.read(playSessionProvider(args));
        if (s.status != PlayStatus.ready) {
          problems.add('$name: not ready (${s.status}, ${s.error})');
          continue;
        }
        final n = c.read(playSessionProvider(args).notifier)..start();
        final format = card['format'] as String;
        if (format == 'ORDER_UP') {
          final ordered = full.values.toList()
            ..sort((a, b) => (a['orderIndex'] as int).compareTo(b['orderIndex'] as int));
          n.answerAll(OrderAnswer([for (final i in ordered) i['id'] as String]));
        } else if (format == 'SORTABLE') {
          n.answerAll(
            BucketsAnswer({
              for (final i in full.values) i['id'] as String: i['bucketId'] as String,
            }),
          );
        } else {
          for (final item in c.read(playSessionProvider(args)).items) {
            final answer = full[item.id]!;
            final ok = await _answer(n, format, answer);
            if (!ok) problems.add('$name/${item.id}: correct answer not accepted ($answer)');
            await Future<void>.delayed(const Duration(milliseconds: 30));
          }
        }
        await _waitFor(
          c,
          args,
          (s) => s.status == PlayStatus.submitted || s.error != null || s.queued,
          seconds: 15,
        );
        s = c.read(playSessionProvider(args));
        final r = s.result;
        if (r == null) {
          problems.add('$name: no result (${s.status}, ${s.error})');
          continue;
        }
        // `extra` (bonus) items score but stay out of the total.
        final scored = full.values.where((i) => i['extra'] != true).length;
        final misses = r.perItem.where((p) => !p.isCorrect).map((p) => p.itemId).toList();
        if (r.correct != r.total || r.total != scored || misses.isNotEmpty) {
          problems.add('$name: server ${r.correct}/${r.total} of $scored; misses $misses');
        }
        if (s.localScore != r.score) {
          problems.add('$name: local score ${s.localScore} != server ${r.score}');
        }
        final row = await sql(
          'SELECT correct, total, score, context FROM "QuizPlay" WHERE id = ${q(r.playId)}',
        );
        if (row != '${r.correct}|${r.total}|${r.score}|SOLO') {
          problems.add('$name: DB row "$row" != result ${r.correct}|${r.total}|${r.score}');
        }
      } finally {
        sub.close();
      }
      // Plays are rate limited (10 per 10 s).
      await Future<void>.delayed(const Duration(milliseconds: 1100));
    }
    expect(problems, isEmpty, reason: problems.join('\n'));
  }, timeout: const Timeout(Duration(minutes: 5)));
}

Future<void> _waitFor(
  ProviderContainer c,
  PlayArgs args,
  bool Function(PlaySessionState) done, {
  int seconds = 10,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (DateTime.now().isBefore(end) && !done(c.read(playSessionProvider(args)))) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

/// Feeds the correct answer for one item the way its input widget would.
Future<bool> _answer(PlaySession n, String format, Map<String, dynamic> item) async {
  final input = item['input'] as Map<String, dynamic>;
  final id = item['id'] as String;
  switch (input['kind']) {
    case 'typed' || 'voice' || 'handwriting':
      final canonical = (item['answer'] as Map)['canonical'] as String;
      return n.answerTyped(canonical) == id;
    case 'mcq':
      return n.answer(id, OptionAnswer(input['correctOptionId'] as String)) ?? false;
    case 'true_false':
      return n.answer(id, TrueFalseAnswer(input['correct'] as bool)) ?? false;
    case 'emoji':
      return n.answer(id, EmojiAnswer(input['correctEmoji'] as String)) ?? false;
    case 'slider':
      n.answer(id, SliderAnswer((input['correctValue'] as num).toDouble()));
      return true;
    case 'point_map':
      final p = input['correctPoint'] as Map;
      n.answer(id, PointAnswer((p['lat'] as num).toDouble(), (p['lng'] as num).toDouble()));
      return true;
    case 'tap_region' when format == 'CLICKABLE':
      return n.answerChip(item['poolOptionId'] as String) != null;
    case 'tap_region':
      return n.answer(id, RegionAnswer(item['regionId'] as String)) ?? false;
  }
  return false;
}
