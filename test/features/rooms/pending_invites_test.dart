import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/rooms/data/pending_invites.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  List<PendingInvite> read() => container.read(pendingInvitesProvider);

  setUp(() {
    socket = FakeGameSocket();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    )..listen(pendingInvitesProvider, (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('a direct invite is kept with its codes and sender', () async {
    socket.push('social:invite', {
      'invite': {
        'code': 'INV1',
        'roomId': 'r1',
        'roomCode': 'ABCD',
        'title': 'Friday night',
        'fromUser': {'id': 'f1', 'name': 'Omar'},
      },
    });
    await flush();
    final i = read().single;
    expect(i.roomCode, 'ABCD');
    expect(i.inviteCode, 'INV1');
    expect(i.fromName, 'Omar');
    expect(i.body, 'Friday night');
  });

  test('one entry per room, newest wins; other notifications are ignored', () async {
    socket
      ..push('social:invite', {
        'invite': {
          'code': 'INV1',
          'roomId': 'r1',
          'roomCode': 'ABCD',
          'fromUser': {'name': 'Omar'},
        },
      })
      ..push('notify', {
        'kind': 'match_starting',
        'title': 'The match is starting',
        'body': '',
        'data': {'roomId': 'r1', 'roomCode': 'ABCD', 'matchId': 'm1'},
      })
      ..push('notify', {
        'kind': 'friend_request',
        'title': 'Salma wants to be friends',
        'data': {'fromUserId': 'f2'},
      });
    await flush();
    expect(read(), hasLength(1));
    expect(read().single.kind, 'match_starting');
    expect(read().single.title, 'The match is starting');
  });

  test('a call from a pinned room waits like an invitation, with the way in', () async {
    socket.push('notify', {
      'kind': 'room_call',
      'title': 'Omar is waiting for you in Thursday crew',
      'data': {'roomId': 'r1', 'roomCode': '123456'},
    });
    await flush();
    expect(read().single.kind, 'room_call');
    expect(read().single.roomCode, '123456');
  });

  test('dismiss and join both clear the entry', () async {
    socket
      ..push('social:invite', {
        'invite': {'code': 'I1', 'roomId': 'r1', 'roomCode': 'AAAA'},
      })
      ..push('social:invite', {
        'invite': {'code': 'I2', 'roomId': 'r2', 'roomCode': 'BBBB'},
      });
    await flush();
    expect(read().map((i) => i.roomCode), ['BBBB', 'AAAA']);
    container.read(pendingInvitesProvider.notifier).dismiss('BBBB');
    expect(read().map((i) => i.roomCode), ['AAAA']);
    container.read(pendingInvitesProvider.notifier).joined(roomId: 'r1');
    expect(read(), isEmpty);
  });

  test('stale invitations are not shown', () {
    container
        .read(pendingInvitesProvider.notifier)
        .add(
          PendingInvite(
            roomCode: 'OLD1',
            kind: 'invite',
            receivedAt: DateTime.now().subtract(const Duration(hours: 1)),
          ),
        );
    expect(read(), hasLength(1));
    expect(read().fresh, isEmpty);
  });
}
