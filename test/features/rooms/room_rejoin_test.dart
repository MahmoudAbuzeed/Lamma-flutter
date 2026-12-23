import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

Map<String, dynamic> _joinAck({int players = 2}) => {
  'ok': true,
  'snapshot': {
    'room': {
      'id': 'r1',
      'code': '123456',
      'hostUserId': 'u1',
      'settings': {'maxPlayers': 8},
    },
    'players': [
      for (var i = 1; i <= players; i++)
        {'userId': 'u$i', 'name': 'Player $i', 'role': i == 1 ? 'HOST' : 'PLAYER'},
    ],
    'me': {'role': 'PLAYER'},
  },
  'match': null,
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  RoomSession read() => container.read(roomControllerProvider('r1'));

  Future<void> join() async {
    socket.acks['room:join'] = (_) => AckOk(_joinAck());
    await container.read(roomControllerProvider('r1').notifier).join();
  }

  setUp(() {
    socket = FakeGameSocket();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    )..listen(roomControllerProvider('r1'), (_, _) {});
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('a room that closed while the app was away is closed for the lobby at the rejoin', () async {
    await join();
    expect(read().status, RoomStatus.joined);

    socket.acks['room:join'] = (_) => const AckErr(code: 'ROOM_NOT_FOUND', message: '');
    await socket.rejoin();

    expect(read().status, RoomStatus.closed);
    expect(socket.currentRoomId, isNull);
    expect(socket.onRejoined, isNull);
    expect(socket.onRejoinRefused, isNull);
  });

  test('a rejoin the server took brings the room back as it is now', () async {
    await join();

    socket.acks['room:join'] = (_) => AckOk(_joinAck(players: 3));
    await socket.rejoin();

    expect(read().status, RoomStatus.joined);
    expect(read().state?.players, hasLength(3));
    expect(socket.currentRoomId, 'r1');
  });

  test('a rejoin that never reached the server, or another refusal, leaves the lobby', () async {
    await join();

    for (final code in ['TIMEOUT', 'NOT_READY', 'NOT_CONNECTED', 'ROOM_PRIVATE']) {
      socket.acks['room:join'] = (_) => AckErr(code: code, message: '');
      await socket.rejoin();
      expect(read().status, RoomStatus.joined, reason: code);
      expect(socket.currentRoomId, 'r1', reason: code);
    }
  });

  test('a player who left is told nothing by a later refusal', () async {
    await join();
    await container.read(roomControllerProvider('r1').notifier).leave();
    expect(socket.onRejoinRefused, isNull);
    expect(read().status, RoomStatus.left);
  });
}
