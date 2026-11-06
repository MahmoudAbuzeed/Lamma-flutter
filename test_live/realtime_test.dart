import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/game_event.dart' show SocialInviteEvent;
import 'package:lamma/core/socket/socket_state.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/push/notify_banner.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';

import 'live.dart';

/// Realtime cycles beyond the plain match: a direct invite reaching an online
/// friend as `notify`, and a player who drops mid-match and resumes from the
/// `room:join` snapshot.
void main() {
  allowRealHttp();

  test('a direct room invite reaches the online invitee and deep-links', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final guest = await liveContainer(t2, socket: true);
    final socket = guest.read(gameSocketProvider)!;
    await _until(() => socket.state.value is SocketConnected, 'socket up');
    // Online invitees get `social:invite` (offline ones a push).
    final notified = Completer<SocialInviteEvent>();
    final sub = socket.on<SocialInviteEvent>().listen((e) {
      if (!notified.isCompleted) notified.complete(e);
    });
    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    try {
      final invite = await RoomsRepository(t1.api).invite(room.id, toUserId: t2.id);
      expect(invite.delivery, 'socket');
      final e = await notified.future.timeout(const Duration(seconds: 10));
      final data = e.data['invite'] as Map<String, dynamic>;
      expect(data['roomCode'], room.code);
      expect(data['code'], invite.code);
      expect((data['fromUser'] as Map)['id'], t1.id);
      // What the banner builds from it opens the room with the invite code.
      expect(
        notifyPath('invite', {'roomCode': data['roomCode'], 'inviteCode': data['code']}),
        Routes.roomByCode(room.code, invite: invite.code),
      );
      // The invitee can join the private room with that code.
      final join = roomControllerProvider(room.id);
      guest.listen(join, (_, _) {});
      expect(
        await guest.read(join.notifier).join(code: room.code, inviteCode: invite.code),
        isTrue,
      );
    } finally {
      await sub.cancel();
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  });

  test('a player who drops mid-match resumes from the snapshot', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final quiz = (await fixtureCards(t1))['mcq-1']!;
    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    final host = await liveContainer(t1, socket: true);
    var guest = await liveContainer(t2, socket: true);
    try {
      for (final c in [host, guest]) {
        await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket');
      }
      final hostRoom = roomControllerProvider(room.id);
      host.listen(hostRoom, (_, _) {});
      guest.listen(roomControllerProvider(room.id), (_, _) {});
      expect(await host.read(hostRoom.notifier).join(), isTrue);
      expect(
        await guest.read(roomControllerProvider(room.id).notifier).join(code: room.code),
        isTrue,
      );
      expect(
        await host
            .read(hostRoom.notifier)
            .start(quizId: quiz['id'] as String, modeRef: quiz['defaultModeId'] as String),
        isNull,
      );
      final matchId = host.read(hostRoom).matchId!;
      // The host keeps the match moving by answering every question.
      var hostAnswered = -1;
      host.listen(matchControllerProvider(matchId), (_, s) async {
        final item = s.item;
        if (item == null) return;
        final n = host.read(matchControllerProvider(matchId).notifier);
        await n.mediaReady(item.itemIdx);
        if (s.canAnswer && hostAnswered != item.itemIdx) {
          hostAnswered = item.itemIdx;
          await n.answer(const TrueFalseAnswer(true));
        }
      });
      await _until(
        () => (host.read(matchControllerProvider(matchId)).item?.itemIdx ?? -1) >= 1,
        'second item',
        timeout: const Duration(seconds: 60),
      );

      // The guest's app dies; a fresh container is the app coming back.
      guest.dispose();
      guest = await liveContainer(t2, socket: true);
      await _until(() => guest.read(gameSocketProvider)!.state.value is SocketConnected, 'back');
      final back = roomControllerProvider(room.id);
      guest.listen(back, (_, _) {});
      expect(await guest.read(back.notifier).join(), isTrue);
      expect(guest.read(back).matchId, matchId, reason: 'the snapshot names the running match');
      guest.listen(matchControllerProvider(matchId), (_, _) {});
      final resumed = guest.read(matchControllerProvider(matchId));
      expect(resumed.standings.map((s) => s.userId), containsAll([t1.id, t2.id]));
      expect(resumed.itemCount, greaterThan(0));
      // Events keep flowing after the resume.
      final idx = resumed.phase.itemIdx;
      await _until(
        () =>
            guest.read(matchControllerProvider(matchId)).phase.itemIdx > idx ||
            guest.read(matchControllerProvider(matchId)).podium != null,
        'next phase after resume',
        timeout: const Duration(seconds: 60),
      );
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}

Future<void> _until(
  bool Function() check,
  String what, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    if (check()) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  fail('timed out waiting for $what');
}
