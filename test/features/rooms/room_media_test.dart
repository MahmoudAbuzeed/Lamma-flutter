import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/shared/audio/sfx_service.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

/// Records the cues the room plays.
class _Sfx extends Fake implements SfxService {
  final played = <Sfx>[];

  @override
  Future<void> play(Sfx sfx, {double volume = 1, double rate = 1}) async => played.add(sfx);
}

void main() {
  late FakeGameSocket socket;
  late ProviderContainer container;
  late _Sfx sfx;

  RoomSession read() => container.read(roomControllerProvider('r1'));

  setUp(() async {
    socket = FakeGameSocket();
    sfx = _Sfx();
    socket.acks['room:join'] = (_) => const AckOk({
      'ok': true,
      'snapshot': {
        'room': {'id': 'r1', 'code': 'ABCD', 'hostUserId': 'h1'},
        'players': [
          {'userId': 'h1', 'name': 'Host', 'role': 'HOST'},
          {'userId': 'u1', 'name': 'Mona'},
          {'userId': 'u2', 'name': 'Omar'},
        ],
        'me': {'role': 'PLAYER'},
      },
      'match': null,
    });
    container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
        sfxServiceProvider.overrideWithValue(sfx),
      ],
    )..listen(roomControllerProvider('r1'), (_, _) {});
    await container.read(roomControllerProvider('r1').notifier).join();
  });

  tearDown(() async {
    container.dispose();
    await socket.closeEvents();
  });

  test('media:participant and media:state mirror each member', () async {
    socket
      ..push('media:participant', {'userId': 'u2', 'joined': true})
      ..push('media:state', {'userId': 'u2', 'mic': false, 'cam': true});
    await flush();
    expect(read().media['u2']!.inCall, isTrue);
    expect(read().media['u2']!.mic, isFalse);
    expect(read().media['u2']!.cam, isTrue);

    socket.push('media:participant', {'userId': 'u2', 'joined': false});
    await flush();
    expect(read().media['u2']!.inCall, isFalse);
  });

  group('the call chime', () {
    test('rings when someone else comes on the call', () async {
      socket.push('media:participant', {'userId': 'u2', 'joined': true});
      await flush();
      expect(sfx.played, [Sfx.callJoin]);
    });

    test('rings on the first mirror of someone who joined, once', () async {
      socket
        ..push('media:state', {'userId': 'u2', 'mic': true, 'cam': false})
        ..push('media:participant', {'userId': 'u2', 'joined': true})
        ..push('media:state', {'userId': 'u2', 'mic': false, 'cam': false});
      await flush();
      expect(sfx.played, [Sfx.callJoin]);
    });

    test('rings when someone turns their camera on', () async {
      socket.push('media:participant', {'userId': 'u2', 'joined': true});
      await flush();
      sfx.played.clear();
      await Future<void>.delayed(RoomController.chimeGap);
      socket.push('media:state', {'userId': 'u2', 'mic': true, 'cam': true});
      await flush();
      expect(sfx.played, [Sfx.callJoin]);
    });

    test('never rings for me', () async {
      socket
        ..push('media:participant', {'userId': 'u1', 'joined': true})
        ..push('media:state', {'userId': 'u1', 'mic': true, 'cam': true});
      await flush();
      expect(sfx.played, isEmpty);
    });

    test('someone leaving does not ring', () async {
      socket.push('media:participant', {'userId': 'u2', 'joined': true});
      await flush();
      sfx.played.clear();
      await Future<void>.delayed(RoomController.chimeGap);
      socket
        ..push('media:participant', {'userId': 'u2', 'joined': false})
        ..push('media:state', {'userId': 'u2', 'mic': false, 'cam': false});
      await flush();
      expect(sfx.played, isEmpty);
    });

    test('two joining together ring once', () async {
      socket
        ..push('media:participant', {'userId': 'u2', 'joined': true})
        ..push('media:participant', {'userId': 'h1', 'joined': true});
      await flush();
      expect(sfx.played, [Sfx.callJoin]);
    });
  });

  test('a host mute of me or everyone bumps mutedSeq; of someone else does not', () async {
    socket.push('media:muted', {'byHost': true, 'userId': 'u2'});
    await flush();
    expect(read().mutedSeq, 0);

    socket.push('media:muted', {'byHost': true, 'userId': 'u1'});
    await flush();
    expect(read().mutedSeq, 1);
    expect(read().mutedUserId, 'u1');

    socket.push('media:muted', {'byHost': true, 'userId': null});
    await flush();
    expect(read().mutedSeq, 2);
    expect(read().mutedUserId, isNull);
  });

  test('preview settings from the host reach everyone', () async {
    socket.push('room:settings_changed', {
      'roomId': 'r1',
      'settings': {'maxPlayers': 8, 'nextQuizId': 'q1', 'nextModeId': 'party'},
    });
    await flush();
    expect(read().state!.room.settings.nextQuizId, 'q1');
    expect(read().state!.room.settings.nextModeId, 'party');
  });
}
