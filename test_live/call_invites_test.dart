import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/socket_state.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';

import 'live.dart';

/// Party-room calls and invitations against the local server: the LiveKit
/// grant per room type, the `media:state` mirror, and an in-app invitation
/// kept on Home's party side until the invitee joins.
void main() {
  allowRealHttp();

  test('public rooms are audio-only; private rooms can have video', () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final repo = RoomsRepository(t1.api);
    final private = (await repo.create(
      lang: 'ar-EG',
      visibility: 'PRIVATE',
      settings: {'videoEnabled': true},
    )).room;
    final public = (await repo.create(
      lang: 'ar-EG',
      visibility: 'PUBLIC',
      settings: {'videoEnabled': true},
    )).room;
    try {
      expect(public.settings.videoEnabled, isFalse, reason: 'forced off in public rooms');
      try {
        final privateGrant = await repo.livekitToken(private.id);
        final publicGrant = await repo.livekitToken(public.id);
        expect(publicGrant.videoAllowed, isFalse);
        expect(privateGrant.canPublish, isTrue);
        final videoFlag = await sql("SELECT enabled FROM \"FeatureFlag\" WHERE key = 'video_rooms'")
            .catchError((_) => '');
        if (videoFlag != 'f') expect(privateGrant.videoAllowed, isTrue);
      } on ApiHttpError catch (e) {
        if (e.code != 'LIVEKIT_OFF' && !e.isFlagOff) rethrow;
        markTestSkipped('LiveKit is off on this server');
      }
    } finally {
      await repo.close(private.id).catchError((_) {});
      await repo.close(public.id).catchError((_) {});
    }
  });

  test("a member's mic state reaches the others", () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    final host = await liveContainer(t1, socket: true);
    final guest = await liveContainer(t2, socket: true);
    try {
      for (final c in [host, guest]) {
        await _until(() => c.read(gameSocketProvider)!.state.value is SocketConnected, 'socket');
        c.listen(roomControllerProvider(room.id), (_, _) {});
      }
      expect(await host.read(roomControllerProvider(room.id).notifier).join(), isTrue);
      expect(
        await guest.read(roomControllerProvider(room.id).notifier).join(code: room.code),
        isTrue,
      );
      guest.read(roomControllerProvider(room.id).notifier).sendMediaState(mic: false, cam: false);
      await _until(
        () => host.read(roomControllerProvider(room.id)).media[t2.id]?.mic == false,
        'mic state mirrored to the host',
      );
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  });

  test("an in-app invitation waits on Home's party side until the room is joined", () async {
    final t1 = await LiveUser.signIn('tester1@dev.local');
    final t2 = await LiveUser.signIn('tester2@dev.local');
    final guest = await liveContainer(t2, socket: true);
    await _until(() => guest.read(gameSocketProvider)!.state.value is SocketConnected, 'socket up');
    guest.listen(pendingInvitesProvider, (_, _) {});
    final room = (await RoomsRepository(t1.api).create(lang: 'ar-EG')).room;
    try {
      final invite = await RoomsRepository(t1.api).invite(room.id, toUserId: t2.id);
      expect(invite.delivery, 'socket');
      await _until(
        () => guest.read(pendingInvitesProvider).any((i) => i.roomCode == room.code),
        'invitation kept',
      );
      final kept = guest.read(pendingInvitesProvider).firstWhere((i) => i.roomCode == room.code);
      expect(kept.inviteCode, invite.code);

      guest.listen(roomControllerProvider(room.id), (_, _) {});
      expect(
        await guest
            .read(roomControllerProvider(room.id).notifier)
            .join(code: room.code, inviteCode: kept.inviteCode),
        isTrue,
      );
      expect(guest.read(pendingInvitesProvider).any((i) => i.roomCode == room.code), isFalse);
    } finally {
      await RoomsRepository(t1.api).close(room.id).catchError((_) {});
    }
  });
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
