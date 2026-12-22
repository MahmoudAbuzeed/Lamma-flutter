import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/moderation/data/moderation_repository.dart';
import 'package:lamma/features/moderation/data/watch_room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Moderation extends Mock implements ModerationRepository;

Map<String, dynamic> _snapshot({String title = 'Family night'}) => {
  'room': {'id': 'r1', 'code': '482913', 'title': title, 'visibility': 'PRIVATE'},
  'players': [
    {'userId': 'u9', 'name': 'Sara', 'role': 'HOST'},
  ],
  'me': {'role': 'OBSERVER'},
};

void main() {
  late FakeGameSocket socket;
  late _Moderation repo;
  late ProviderContainer container;

  WatchView read() => container.read(watchRoomControllerProvider('r1'));

  Future<void> start(Ack<Map<String, dynamic>> Function(Map<String, dynamic>) ack) async {
    socket.acks['mod:watch'] = ack;
    container.listen(watchRoomControllerProvider('r1'), (_, _) {});
    await flush();
    await flush();
  }

  setUp(() {
    socket = FakeGameSocket();
    repo = _Moderation();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        moderationRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('watches unseen: the room, the hidden call seat, and a re-watch on reconnect', () async {
    await start(
      (_) => AckOk({
        'ok': true,
        'snapshot': _snapshot(),
        'match': null,
        'livekit': {'url': 'wss://lk', 'token': 't', 'identity': 'watch-u1-ab12'},
      }),
    );
    expect(socket.payloadsOf('mod:watch').single, {'roomId': 'r1'});
    expect(read().status, WatchStatus.watching);
    expect(read().room!.room.title, 'Family night');
    expect(read().room!.myRole, 'OBSERVER');
    expect(read().seat!.identity, 'watch-u1-ab12');
    expect(socket.watchingRoomId, 'r1');
    expect(socket.onRewatched, isNotNull);
    // Nothing a member would send.
    expect(socket.sent.map((s) => s.$1), ['mod:watch']);
  });

  test('reads the room again after one of its events, and stops when it closes', () async {
    when(
      () => repo.roomView('r1'),
    ).thenAnswer((_) async => (room: RoomState.fromJson(_snapshot(title: 'Renamed')), match: null));
    await start((_) => AckOk({'ok': true, 'snapshot': _snapshot(), 'match': null}));
    socket
      ..push('room:player_joined', {
        'roomId': 'r1',
        'player': {'userId': 'u5', 'name': 'Omar'},
      })
      ..push('room:presence', {'roomId': 'other', 'userId': 'x', 'connected': true});
    await Future<void>.delayed(WatchRoomController.settle + const Duration(milliseconds: 100));
    verify(() => repo.roomView('r1')).called(1);
    expect(read().room!.room.title, 'Renamed');

    socket.push('room:closed', {'roomId': 'r1'});
    await flush();
    expect(read().status, WatchStatus.closed);
  });

  test('a closed room and a refusal are told apart', () async {
    await start((_) => const AckErr(code: 'ROOM_NOT_FOUND', message: ''));
    expect(read().status, WatchStatus.closed);

    container.dispose();
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        moderationRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    );
    await start((_) => const AckErr(code: 'SUPER_ADMIN_REQUIRED', message: ''));
    expect(read().status, WatchStatus.failed);
    expect(read().errorCode, 'SUPER_ADMIN_REQUIRED');
    expect(socket.watchingRoomId, isNull);
  });

  test('the watch ends with its report: no seat, and none taken again on reconnect', () async {
    await start(
      (_) => AckOk({
        'ok': true,
        'snapshot': _snapshot(),
        'match': null,
        'livekit': {'url': 'wss://lk', 'token': 't', 'identity': 'watch-u1-ab12'},
      }),
    );
    socket.push('mod:watch_ended', {'roomId': 'other'});
    await flush();
    expect(read().status, WatchStatus.watching);

    socket.push('mod:watch_ended', {'roomId': 'r1'});
    await flush();
    expect(read().status, WatchStatus.ended);
    expect(read().seat, isNull);
    expect(socket.watchingRoomId, isNull);
    expect(socket.onRewatched, isNull);
  });

  test('a room nobody reported is refused, and no seat is held', () async {
    await start((_) => const AckErr(code: 'ROOM_NOT_REPORTED', message: ''));
    expect(read().status, WatchStatus.failed);
    expect(read().errorCode, 'ROOM_NOT_REPORTED');
    expect(read().seat, isNull);
    expect(socket.watchingRoomId, isNull);
  });

  test('leaving the screen stops watching', () async {
    await start((_) => AckOk({'ok': true, 'snapshot': _snapshot(), 'match': null}));
    container.dispose();
    await flush();
    expect(socket.payloadsOf('mod:unwatch').single, {'roomId': 'r1'});
    expect(socket.watchingRoomId, isNull);
    expect(socket.onRewatched, isNull);
  });
}
