import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/socket_state.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';

import 'live.dart';

/// A two-player room match over real sockets, driven through the app's room and
/// match controllers: tester1 hosts and answers right, tester2 answers wrong.
/// Checks the podium and the stored match.
void main() {
  allowRealHttp();

  test('room match from lobby to podium', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final quiz = (await fixtureCards(t1))['mcq-1']!;
    final doc = fixtureDoc('mcq-1');
    final items = {
      for (final i in (doc['items'] as List<dynamic>).cast<Map<String, dynamic>>())
        i['id'] as String: i,
    };

    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    final host = await liveContainer(t1, socket: true);
    final guest = await liveContainer(t2, socket: true);
    try {
      for (final c in [host, guest]) {
        await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket up');
      }
      final hostRoom = roomControllerProvider(room.id);
      final guestRoom = roomControllerProvider(room.id);
      host.listen(hostRoom, (_, _) {});
      guest.listen(guestRoom, (_, _) {});
      expect(await host.read(hostRoom.notifier).join(), isTrue);
      expect(await guest.read(guestRoom.notifier).join(code: room.code), isTrue);

      final err = await host
          .read(hostRoom.notifier)
          .start(quizId: quiz['id'] as String, modeRef: quiz['defaultModeId'] as String);
      expect(err, isNull, reason: '${err?.code} ${err?.message}');
      await _until(() => guest.read(guestRoom).matchId != null, 'guest learns the match');
      final matchId = host.read(hostRoom).matchId!;
      expect(guest.read(guestRoom).matchId, matchId);

      final players = {host: true, guest: false};
      final answeredIdx = {host: -1, guest: -1};
      final readied = {host: -1, guest: -1};
      for (final c in players.keys) {
        c.listen(matchControllerProvider(matchId), (_, s) async {
          final item = s.item;
          if (item != null && readied[c] != item.itemIdx) {
            readied[c] = item.itemIdx;
            await c.read(matchControllerProvider(matchId).notifier).mediaReady(item.itemIdx);
          }
          if (item != null && s.canAnswer && answeredIdx[c] != item.itemIdx) {
            answeredIdx[c] = item.itemIdx;
            final full = items[item.item.id]!;
            final payload = _payload(full['input'] as Map<String, dynamic>, right: players[c]!);
            await c.read(matchControllerProvider(matchId).notifier).answer(payload);
          }
        });
      }

      await _until(
        () => host.read(matchControllerProvider(matchId)).podium != null,
        'podium',
        timeout: const Duration(minutes: 3),
      );
      final podium = host.read(matchControllerProvider(matchId)).podium!;
      final byUser = {for (final s in podium.standings) s.userId: s};
      expect(byUser.keys, containsAll([t1.id, t2.id]));
      expect(byUser[t1.id]!.score, greaterThan(0));
      expect(byUser[t2.id]!.score, 0);
      expect(byUser[t1.id]!.rank, 1);
      expect(podium.xp[t1.id], greaterThan(0));
      expect(
        guest.read(matchControllerProvider(matchId)).podium?.standings.first.userId,
        t1.id,
        reason: 'the guest sees the same podium',
      );

      await _until(
        () async => await sql('SELECT status FROM "Match" WHERE id = ${q(matchId)}') == 'FINISHED',
        'match row finished',
      );
      expect(
        await sql(
          'SELECT "finalScore" FROM "MatchPlayer" WHERE "matchId" = ${q(matchId)} '
          'AND "userId" = ${q(t1.id)}',
        ),
        '${byUser[t1.id]!.score}',
      );
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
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
