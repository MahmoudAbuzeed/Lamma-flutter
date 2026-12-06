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

/// Parties over real sockets against the local backend.
///
/// The table game: tester1 hosts and plays, tester2 answers right on high
/// values, tester3 answers wrong on low ones. Covers the lobby's settings, the
/// value sent with the answer, who sees whose answer and when, the host's
/// See answer, judging (the host's own row too), scores after every question,
/// the finale's votes, bets and table, and what is stored.
///
/// The referee game: a match that asks for nothing still plays the way it
/// did before the table flow existed.
void main() {
  allowRealHttp();

  Map<String, Map<String, dynamic>> fixtureItems() => {
    for (final n in ['mcq-1', 'mcq-2', 'mcq-3', 'mcq-4', 'mcq-5'])
      for (final i in (fixtureDoc(n)['items'] as List<dynamic>).cast<Map<String, dynamic>>())
        i['id'] as String: i,
  };

  AnswerPayload answerFor(Map<String, Map<String, dynamic>> items, MatchItem item, bool right) {
    final full = items[item.item.id];
    return full == null
        ? _anyPayload(item)
        : _payload(full['input'] as Map<String, dynamic>, right: right);
  }

  test('a table party from the lobby to the winner', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final t3 = await LiveUser.signIn('tester3@dev.local');
    final quizId = (await fixtureCards(t1))['mcq-1']!['id'] as String;
    final items = fixtureItems();

    final room = (await RoomsRepository(t1.api).create(
      lang: 'ar-EG',
      settings: {
        'nextQuizId': quizId,
        'nextModeId': 'party',
        'nextPartyFlow': 'table',
        'nextHostPlays': true,
        'nextItemCount': 3,
        'nextItemSeconds': 20,
      },
    )).room;
    expect(room.settings.tableParty, isTrue);
    expect(room.settings.nextItemCount, 3);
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
        // What the host set up is in the lobby everyone joins.
        final seen = c.read(roomControllerProvider(room.id)).state!.room.settings;
        expect((seen.nextItemCount, seen.nextItemSeconds, seen.tableParty), (3, 20, true));
      }

      // Start names the quiz and the mode; the rest comes from the settings.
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
      final right = {host: true, p2: true, p3: false};

      final readied = {for (final c in all) c: -1};
      final sent = {for (final c in all) c: -1};
      final voted = <ProviderContainer>{};
      final bet = <ProviderContainer, int>{};
      final stepped = <int>{};
      final checks = <String>{};
      final failures = <Object>[];
      void guard(void Function() body) {
        try {
          body();
        } catch (e) {
          failures.add(e);
        }
      }

      Future<void> send(ProviderContainer c, MatchItem item) async {
        final s = st(c);
        if (!s.isFinaleItem) {
          // The right answers go on the high values, the wrong ones on the low.
          final value = right[c]! ? s.remaining.reduce(math.max) : s.remaining.reduce(math.min);
          if (c == p2 && item.itemIdx == 1 && checks.add('spent')) {
            final spent = s.picksUsed.first;
            final status = await ctl(c).answer(answerFor(items, item, true), wager: spent);
            guard(() {
              expect(status, 'bad_wager', reason: 'a value already played');
              expect(st(c).canAnswer, isTrue, reason: 'nothing was stored');
            });
          }
          ctl(c).choosePick(value);
          guard(() => expect(st(c).draftPick, value));
        }
        // The host answers last on the first question, to see what reaches whom.
        if (c == host && item.itemIdx == 0) {
          await _until(() => st(host).answeredIds.length == 2, 'both players answered');
          guard(() {
            expect(st(host).answeredIds, {t2.id, t3.id});
            expect(st(host).peerAnswers, isEmpty, reason: 'no answer before your own');
          });
          checks.add('hidden');
        }
        final status = await ctl(c).answer(
          answerFor(items, item, right[c]!),
          wager: st(c).isFinaleItem ? null : st(c).draftPick,
        );
        guard(() => expect(status, 'accepted'));
        if (c == host && item.itemIdx == 0) {
          guard(() {
            expect(st(host).peerAnswers.keys, containsAll([t2.id, t3.id]));
            expect(st(host).peerAnswers[t2.id]!.wager, 3);
          });
          checks.add('fed');
        }
      }

      for (final c in all) {
        c.listen(match, (_, s) async {
          final item = s.item;
          if (item != null && readied[c] != item.itemIdx) {
            readied[c] = item.itemIdx;
            await ctl(c).mediaReady(item.itemIdx);
          }
          if (s.phaseKind == MatchPhase.question &&
              item != null &&
              item.itemIdx == s.phase.itemIdx &&
              s.canAnswer &&
              sent[c] != item.itemIdx) {
            sent[c] = item.itemIdx;
            await send(c, item);
          }
          if (s.phaseKind == MatchPhase.finaleVote && voted.add(c)) {
            guard(() => expect(s.canAnswer, isFalse));
            await ctl(c).vote(right[c]! ? 'HARD' : 'EASY');
          }
          if (s.phaseKind == MatchPhase.finaleWager &&
              s.finale?.wagers == null &&
              !bet.containsKey(c)) {
            // Nothing, half or all: the three stakes the screen offers.
            bet[c] = c == p3 ? s.finaleStakes.first : s.finaleStakes.last;
            final ok = await ctl(c).finaleWager(bet[c]!);
            guard(() => expect(ok, isTrue));
          }
        });
      }

      // The host moves the game on at every hold.
      host.listen(match, (_, s) async {
        final held =
            s.phaseKind == MatchPhase.locked ||
            (s.phaseKind == MatchPhase.reveal && s.reveal != null) ||
            s.phaseKind == MatchPhase.leaderboard ||
            (s.phaseKind == MatchPhase.finaleWager && s.finale?.wagers != null);
        if (!held || !stepped.add(s.phase.phaseSeq)) return;
        if (s.phaseKind == MatchPhase.locked && s.phase.itemIdx == 0) {
          // Answers are closed: everyone holds the same full list, and only the host moves on.
          for (final c in all) {
            await _until(() => st(c).peerAnswers.length == 3, 'the full list of answers');
          }
          final refused = await ctl(p2).next();
          guard(() => expect(refused?.code, 'NOT_HOST'));
          checks.add('held');
        }
        if (s.phaseKind == MatchPhase.reveal && s.reveal!.itemIdx == 0 && checks.add('judged')) {
          // The table has not moved the totals yet; the host then judges their own row.
          guard(() {
            expect(s.reveal!.forUser(t1.id)!.isCorrect, isTrue);
            expect(s.standingOf(t1.id)!.score, 0, reason: 'totals come with the scores');
          });
          final err = await ctl(host).overrideVerdict(t1.id, false);
          guard(() => expect(err, isNull, reason: '${err?.code} ${err?.message}'));
          for (final c in [p2, p3]) {
            await _until(() => st(c).reveal?.forUser(t1.id)?.isCorrect == false, 'correction seen');
          }
        }
        if (s.phaseKind == MatchPhase.leaderboard && s.phase.itemIdx == 0) {
          await _until(() => st(p3).phaseKind == MatchPhase.leaderboard, 'scores on a player');
          guard(() {
            // p2 +3; a wrong main answer scores 0 (contracts 0.21.0), for p3 and
            // for the host after judging their own right answer wrong.
            expect(st(p3).standingOf(t2.id)!.score, 3);
            expect(st(p3).standingOf(t3.id)!.score, 0);
            expect(st(p3).standingOf(t1.id)!.score, 0);
            expect(
              st(p3).reveal?.forUser(t2.id)?.points,
              3,
              reason: 'the delta stays for the scores',
            );
            expect(st(host).pickOutcomes, {3: false});
            expect(st(p2).pickOutcomes, {3: true});
          });
          checks.add('scores');
        }
        if (s.phaseKind == MatchPhase.finaleWager) {
          guard(() {
            final table = s.finale!.wagers!;
            expect(table.map((w) => w.userId).toSet(), {t1.id, t2.id, t3.id});
            expect(table.firstWhere((w) => w.userId == t3.id).wager, 0);
            expect(s.finale!.votes.keys, containsAll([t1.id, t2.id, t3.id]));
          });
          checks.add('stakes');
        }
        final err = await ctl(host).next();
        guard(() => expect(err, isNull, reason: '${err?.code} ${err?.message}'));
      });

      await _until(() => all.every((c) => st(c).isTable), 'the table flow is known');
      expect(st(host).isHost, isTrue);
      expect(st(host).isReferee, isFalse);
      expect(st(host).standings.map((s) => s.userId), contains(t1.id));
      expect(st(p2).itemCount, 3);
      expect(st(p2).itemTimeMs, 20000);

      await _until(() => st(p3).podium != null, 'podium', timeout: const Duration(minutes: 4));
      expect(failures, isEmpty);
      expect(checks, containsAll(['hidden', 'fed', 'held', 'judged', 'scores', 'spent', 'stakes']));
      expect(bet[p3], 0);
      expect(bet[p2], greaterThan(0));

      final podium = st(p3).podium!;
      final byUser = {for (final s in podium.standings) s.userId: s};
      expect(byUser.keys, containsAll([t1.id, t2.id, t3.id]), reason: 'the host is ranked');
      expect(byUser[t2.id]!.rank, 1);

      await _until(
        () async => await sql('SELECT status FROM "Match" WHERE id = ${q(matchId)}') == 'FINISHED',
        'match row finished',
      );
      expect(
        await sql("SELECT rules->'party'->>'flow' FROM \"Match\" WHERE id = ${q(matchId)}"),
        'table',
      );
      expect(
        await sql('SELECT jsonb_array_length("itemOrder") FROM "Match" WHERE id = ${q(matchId)}'),
        '3',
      );
      for (final t in [t1, t2, t3]) {
        expect(
          await sql(
            'SELECT "finalScore" FROM "MatchPlayer" WHERE "matchId" = ${q(matchId)} '
            'AND "userId" = ${q(t.id)}',
          ),
          '${byUser[t.id]!.score}',
        );
      }
      expect(
        await sql(
          'SELECT count(*) FROM "Answer" WHERE "matchId" = ${q(matchId)} '
          'AND "userId" = ${q(t1.id)} AND "itemIdx" = 0 AND "isCorrect" = false',
        ),
        '1',
        reason: "the host's call on their own answer is stored",
      );

      // Another pack from the winner screen: the same room and the same people.
      await _until(
        () async => await sql('SELECT status FROM "Room" WHERE id = ${q(room.id)}') == 'OPEN',
        'room open again',
      );
      final nextQuizId = (await fixtureCards(t1))['mcq-2']!['id'] as String;
      final hostRoom = host.read(roomControllerProvider(room.id).notifier);
      final patchErr = await hostRoom.updateSettings({
        'nextQuizId': nextQuizId,
        'nextModeId': 'party',
      });
      expect(patchErr, isNull, reason: '${patchErr?.code} ${patchErr?.message}');
      expect(
        host.read(roomControllerProvider(room.id)).state!.room.settings.nextQuizId,
        nextQuizId,
      );
      final againErr = await hostRoom.start(quizId: nextQuizId, modeRef: 'party');
      expect(againErr, isNull, reason: '${againErr?.code} ${againErr?.message}');
      final nextMatchId = host.read(roomControllerProvider(room.id)).matchId!;
      expect(nextMatchId, isNot(matchId));
      for (final c in [p2, p3]) {
        await _until(
          () => c.read(roomControllerProvider(room.id)).matchId == nextMatchId,
          'the next match',
        );
      }
      expect(await sql('SELECT "quizId" FROM "Match" WHERE id = ${q(nextMatchId)}'), nextQuizId);
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  test('a party that asks for nothing is still the referee game', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final quizId = (await fixtureCards(t1))['mcq-1']!['id'] as String;
    final items = fixtureItems();
    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    final host = await liveContainer(t1, socket: true);
    final p2 = await liveContainer(t2, socket: true);
    try {
      for (final c in [host, p2]) {
        await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket up');
        c.listen(roomControllerProvider(room.id), (_, _) {});
      }
      expect(await host.read(roomControllerProvider(room.id).notifier).join(), isTrue);
      expect(await p2.read(roomControllerProvider(room.id).notifier).join(code: room.code), isTrue);
      final startErr = await host
          .read(roomControllerProvider(room.id).notifier)
          .start(quizId: quizId, modeRef: 'party');
      expect(startErr, isNull, reason: '${startErr?.code} ${startErr?.message}');
      await _until(() => p2.read(roomControllerProvider(room.id)).matchId != null, 'match id');
      final matchId = host.read(roomControllerProvider(room.id)).matchId!;
      final match = matchControllerProvider(matchId);
      LiveMatchState st(ProviderContainer c) => c.read(match);
      for (final c in [host, p2]) {
        c.listen(match, (_, s) async {
          final item = s.item;
          if (item != null && s.phaseKind == MatchPhase.roundIntro) {
            await c.read(match.notifier).mediaReady(item.itemIdx);
          }
        });
      }

      await _until(() => st(p2).isParty && st(host).isParty, 'party rules known');
      expect(st(p2).isTable, isFalse);
      expect(st(host).isReferee, isTrue);
      expect(st(host).standings.map((s) => s.userId), isNot(contains(t1.id)));
      expect(st(p2).itemCount, 5, reason: 'the whole quiz');

      await _until(
        () => st(p2).phaseKind == MatchPhase.question && st(p2).item?.itemIdx == 0,
        'first question',
      );
      // The value rides on the answer here too.
      p2.read(match.notifier).choosePick(5);
      expect(
        await p2
            .read(match.notifier)
            .answer(answerFor(items, st(p2).item!, false), wager: st(p2).draftPick),
        'accepted',
      );
      expect(st(p2).pick, 5);
      expect(st(p2).remaining, [1, 2, 3, 4]);
      expect(st(p2).peerAnswers, isEmpty);
      // LOCKED passes on its own and the reveal follows; nothing waits for the referee.
      await _until(() => st(host).reveal?.itemIdx == 0, 'the reveal, with no See answer');
      expect(st(host).phaseKind, MatchPhase.reveal);
      expect(st(p2).standingOf(t2.id)!.score, -5);
      expect(st(p2).pickOutcomes, {5: false});
      expect(await host.read(match.notifier).overrideVerdict(t2.id, true), isNull);
      await _until(() => st(p2).standingOf(t2.id)!.score == 5, 'the referee corrected the row');
      expect(await host.read(match.notifier).next(), isNull);
      await _until(() => st(p2).phase.itemIdx == 1, 'the next question, with no scores between');
      expect(st(p2).picksUsed, [5]);
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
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
