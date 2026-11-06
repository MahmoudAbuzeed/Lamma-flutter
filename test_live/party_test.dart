import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/socket_state.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';

import 'live.dart';

/// A party over real sockets: tester1 hosts and referees, tester2 picks high
/// and answers right, tester3 picks once then lets the server assign picks and
/// answers wrong. Covers the lobby preview, picks, host override and Next, the
/// finale vote, bet and question, and the stored result.
void main() {
  allowRealHttp();

  test('party from lobby preview to podium', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final t3 = await LiveUser.signIn('tester3@dev.local');
    final quiz = (await fixtureCards(t1))['mcq-1']!;
    final quizId = quiz['id'] as String;
    final items = {
      for (final n in ['mcq-1', 'mcq-2', 'mcq-3', 'mcq-4', 'mcq-5'])
        for (final i in (fixtureDoc(n)['items'] as List<dynamic>).cast<Map<String, dynamic>>())
          i['id'] as String: i,
    };

    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    final host = await liveContainer(t1, socket: true);
    final p2 = await liveContainer(t2, socket: true);
    final p3 = await liveContainer(t3, socket: true);
    final all = [host, p2, p3];
    try {
      for (final c in all) {
        await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket up');
        c.listen(roomControllerProvider(room.id), (_, _) {});
      }
      expect(await host.read(roomControllerProvider(room.id).notifier).join(), isTrue);
      for (final c in [p2, p3]) {
        expect(
          await c.read(roomControllerProvider(room.id).notifier).join(code: room.code),
          isTrue,
        );
      }

      // The host's pick reaches everyone before the start.
      final previewErr = await host.read(roomControllerProvider(room.id).notifier).updateSettings({
        'nextQuizId': quizId,
        'nextModeId': 'party',
      });
      expect(previewErr, isNull, reason: '${previewErr?.code} ${previewErr?.message}');
      for (final c in [p2, p3]) {
        await _until(
          () => c.read(roomControllerProvider(room.id)).state?.room.settings.nextQuizId == quizId,
          'preview reaches a player',
        );
      }

      final startErr = await host
          .read(roomControllerProvider(room.id).notifier)
          .start(quizId: quizId, modeRef: 'party');
      expect(startErr, isNull, reason: '${startErr?.code} ${startErr?.message}');
      for (final c in [p2, p3]) {
        await _until(() => c.read(roomControllerProvider(room.id)).matchId != null, 'match id');
      }
      final matchId = host.read(roomControllerProvider(room.id)).matchId!;
      final match = matchControllerProvider(matchId);
      MatchController ctl(ProviderContainer c) => c.read(match.notifier);
      LiveMatchState st(ProviderContainer c) => c.read(match);

      final notHostChecked = <bool>[false];
      final overridden = <bool>[false];
      final duplicateChecked = <bool>[false];
      final p2Picks = <int>[];
      final nextSent = <int>{};
      final answered = {p2: -1, p3: -1};
      final picked = {p2: -1, p3: -1};
      final voted = <ProviderContainer>{};
      final bet = <ProviderContainer, int>{};
      final readied = {for (final c in all) c: -1};

      for (final c in all) {
        c.listen(match, (_, s) async {
          final item = s.item;
          if (item != null && readied[c] != item.itemIdx) {
            readied[c] = item.itemIdx;
            await ctl(c).mediaReady(item.itemIdx);
          }
        });
      }

      // Players.
      for (final c in [p2, p3]) {
        final right = c == p2;
        c.listen(match, (_, s) async {
          final item = s.item;
          if (s.phaseKind == MatchPhase.question &&
              item != null &&
              item.itemIdx == s.phase.itemIdx) {
            if (!s.isFinaleItem && picked[c] != item.itemIdx && s.pick == null) {
              picked[c] = item.itemIdx;
              if (c == p2) {
                if (item.itemIdx == 1 && !duplicateChecked[0]) {
                  duplicateChecked[0] = true;
                  expect(await ctl(c).pick(p2Picks.first), isFalse, reason: 'a spent value');
                }
                final v = s.remaining.reduce(math.max);
                expect(await ctl(c).pick(v), isTrue);
                p2Picks.add(v);
              } else if (item.itemIdx == 0) {
                expect(await ctl(c).pick(s.remaining.reduce(math.min)), isTrue);
              }
              if (item.itemIdx == 0 && c == p2 && !notHostChecked[0]) {
                notHostChecked[0] = true;
                expect((await ctl(c).next())?.code, 'NOT_HOST');
              }
            }
            final ready = s.isFinaleItem || c == p3 || st(c).pick != null;
            if (ready && st(c).canAnswer && answered[c] != item.itemIdx) {
              answered[c] = item.itemIdx;
              final full = items[item.item.id];
              final payload = full == null
                  ? _anyPayload(item)
                  : _payload(full['input'] as Map<String, dynamic>, right: right);
              await ctl(c).answer(payload);
            }
          }
          if (s.phaseKind == MatchPhase.finaleVote && !voted.contains(c)) {
            voted.add(c);
            expect(await ctl(c).vote(right ? 'HARD' : 'EASY'), isTrue);
          }
          if (s.phaseKind == MatchPhase.finaleWager && !bet.containsKey(c)) {
            bet[c] = right ? s.finaleMax : 0;
            expect(await ctl(c).finaleWager(bet[c]!), isTrue);
          }
        });
      }

      // The referee.
      host.listen(match, (_, s) async {
        final paced = s.phaseKind == MatchPhase.reveal || s.phaseKind == MatchPhase.leaderboard;
        if (!paced || s.reveal == null && s.phaseKind == MatchPhase.reveal) return;
        if (!nextSent.add(s.phase.phaseSeq)) return;
        if (s.phaseKind == MatchPhase.reveal && s.reveal!.itemIdx == 0 && !overridden[0]) {
          overridden[0] = true;
          final wrong = s.reveal!.forUser(t3.id)!;
          expect(wrong.isCorrect, isFalse);
          final err = await ctl(host).overrideVerdict(t3.id, true);
          expect(err, isNull, reason: '${err?.code} ${err?.message}');
          for (final c in [p2, p3]) {
            await _until(() => st(c).reveal?.forUser(t3.id)?.isCorrect == true, 'correction seen');
            expect(st(c).standingOf(t3.id)!.score, st(host).standingOf(t3.id)!.score);
          }
        }
        final err = await ctl(host).next();
        expect(err, isNull, reason: '${err?.code} ${err?.message}');
      });

      await _until(() => st(p2).isParty && st(host).isParty, 'party rules known');
      expect(st(host).isReferee, isTrue);
      expect(st(host).standings.map((s) => s.userId), isNot(contains(t1.id)));
      expect(st(p2).isParty, isTrue);
      expect(st(p2).hostUserId, t1.id);

      await _until(() => st(host).podium != null, 'podium', timeout: const Duration(minutes: 4));
      expect(overridden[0], isTrue);
      expect(notHostChecked[0], isTrue);
      expect(duplicateChecked[0], isTrue);
      expect(p2Picks.toSet(), hasLength(p2Picks.length), reason: 'each value spent once');

      // The local catalog has same-format, same-language quizzes, so a finale is played.
      expect(voted, hasLength(2));
      expect(st(p2).finale?.difficulty, isIn(['EASY', 'MEDIUM', 'HARD']));
      expect(bet[p2], greaterThan(0));
      expect(bet[p3], 0);

      final podium = st(host).podium!;
      final byUser = {for (final s in podium.standings) s.userId: s};
      expect(byUser.keys, isNot(contains(t1.id)), reason: 'the referee is not ranked');
      expect(byUser.keys, containsAll([t2.id, t3.id]));
      expect(byUser[t2.id]!.rank, 1);

      await _until(
        () async => await sql('SELECT status FROM "Match" WHERE id = ${q(matchId)}') == 'FINISHED',
        'match row finished',
      );
      expect(
        await sql(
          'SELECT "finalScore" FROM "MatchPlayer" WHERE "matchId" = ${q(matchId)} '
          'AND "userId" = ${q(t2.id)}',
        ),
        '${byUser[t2.id]!.score}',
      );
      final itemCount = st(p2).itemCount;
      final finaleRow = await sql(
        'SELECT points FROM "Answer" WHERE "matchId" = ${q(matchId)} '
        'AND "userId" = ${q(t2.id)} AND "itemIdx" = $itemCount',
      );
      expect(int.parse(finaleRow).abs(), bet[p2], reason: 'the finale answer moved the bet');
      expect(
        await sql(
          'SELECT count(*) FROM "Answer" WHERE "matchId" = ${q(matchId)} '
          'AND "userId" = ${q(t3.id)} AND "itemIdx" = 0 AND "isCorrect" = true',
        ),
        '1',
        reason: 'the override is stored',
      );
      expect(
        await sql(
          'SELECT count(*) FROM "MatchPlayer" WHERE "matchId" = ${q(matchId)} '
          'AND "userId" = ${q(t1.id)}',
        ),
        '0',
      );
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

AnswerPayload _payload(Map<String, dynamic> input, {required bool right}) {
  switch (input['kind']) {
    case 'mcq':
      final correct = input['correctOptionId'] as String;
      final options = (input['options'] as List<dynamic>).cast<Map<String, dynamic>>();
      return OptionAnswer(
        right ? correct : options.firstWhere((o) => o['id'] != correct)['id'] as String,
      );
    case 'true_false':
      final correct = input['correct'] as bool;
      return TrueFalseAnswer(right ? correct : !correct);
  }
  throw StateError('unexpected input ${input['kind']}');
}

/// A finale item from a quiz outside the fixtures: any valid answer.
AnswerPayload _anyPayload(MatchItem item) {
  final options = item.item.input.options ?? const [];
  return options.isNotEmpty ? OptionAnswer(options.first.id) : const TrueFalseAnswer(true);
}

Future<void> _until(
  Object Function() check,
  String what, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    final v = check();
    if (v is Future<bool> ? await v : v == true) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  fail('timed out waiting for $what');
}
