import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

Map<String, dynamic> _joinAck({Map<String, dynamic>? scheduledRematch}) => {
  'ok': true,
  'snapshot': {
    'room': {
      'id': 'r1',
      'code': 'ABCD',
      'hostUserId': 'u1',
      'settings': {'maxPlayers': 8, 'autoRematch': true},
    },
    'players': [
      {'userId': 'u1', 'name': 'Mona', 'role': 'HOST'},
      {'userId': 'u2', 'name': 'Omar'},
    ],
    'scheduledRematch': scheduledRematch,
    'me': {'role': 'PLAYER'},
  },
  'match': null,
};

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  RoomSession read() => container.read(roomControllerProvider('r1'));

  Future<void> join(Map<String, dynamic>? scheduledRematch) async {
    socket.acks['room:join'] = (_) => AckOk(_joinAck(scheduledRematch: scheduledRematch));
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

  test('joining during a countdown restores it from the snapshot', () async {
    await join({
      'afterMatchId': 'm1',
      'quizId': 'q1',
      'modeId': 'classic',
      'difficulty': 'MEDIUM',
      'startsAt': 1_800_000_000_000,
    });
    expect(read().rematchAt, DateTime.fromMillisecondsSinceEpoch(1_800_000_000_000));
    expect(read().rematchQuizId, 'q1');
    expect(read().rematchModeId, 'classic');
  });

  test('a snapshot without a countdown clears a stale one', () async {
    await join(null);
    socket.push('room:rematch_scheduled', {
      'roomId': 'r1',
      'afterMatchId': 'm1',
      'quizId': 'q1',
      'modeId': 'classic',
      'startsAt': 1_800_000_000_000,
      'serverNow': 1,
    });
    await flush();
    expect(read().rematchAt, isNotNull);

    await join(null);
    expect(read().rematchAt, isNull);
  });
}
