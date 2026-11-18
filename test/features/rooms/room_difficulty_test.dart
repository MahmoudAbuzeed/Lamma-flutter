import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;

  RoomSession read() => container.read(roomControllerProvider('r1'));

  setUp(() async {
    socket = FakeGameSocket();
    socket.acks['room:join'] = (_) => const AckOk({
      'ok': true,
      'snapshot': {
        'room': {
          'id': 'r1',
          'code': 'ABCD',
          'hostUserId': 'u1',
          'settings': {'maxPlayers': 8, 'nextQuizId': 'q1', 'nextModeId': 'classic'},
        },
        'players': [
          {'userId': 'u1', 'name': 'Mona', 'role': 'HOST'},
          {'userId': 'u2', 'name': 'Omar'},
        ],
        'me': {'role': 'HOST'},
      },
      'match': null,
    });
    socket.acks['room:start'] = (_) => const AckOk({'matchId': 'm1'});
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    )..listen(roomControllerProvider('r1'), (_, _) {});
    await container.read(roomControllerProvider('r1').notifier).join();
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('the host sends the level choice with the settings patch and the start', () async {
    final room = container.read(roomControllerProvider('r1').notifier);
    await room.updateSettings({'nextDifficulty': 'RANDOM'});
    expect(socket.payloadsOf('room:settings').single['patch'], {'nextDifficulty': 'RANDOM'});

    await room.start(quizId: 'q1', modeRef: 'classic', difficulty: 'HARD');
    final start = socket.payloadsOf('room:start').single;
    expect(start['difficulty'], 'HARD');
    expect(start['quizId'], 'q1');
    expect(read().matchId, 'm1');

    await room.start(quizId: 'q1', modeRef: 'classic');
    expect(socket.payloadsOf('room:start').last.containsKey('difficulty'), isFalse);
  });

  test('settings_changed carries the level everyone sees in the lobby', () async {
    socket.push('room:settings_changed', {
      'settings': {
        'maxPlayers': 8,
        'nextQuizId': 'q1',
        'nextModeId': 'classic',
        'nextDifficulty': 'HARD',
      },
      'serverNow': 1,
    });
    await flush();
    expect(read().state?.room.settings.nextDifficulty, 'HARD');
  });
}
