import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/features/nearby/data/nearby_access.dart';
import 'package:lamma/features/nearby/data/nearby_memory.dart';
import 'package:lamma/features/nearby/data/nearby_radio.dart';
import 'package:lamma/features/nearby/data/nearby_share.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_nearby_radio.dart';
import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

Map<String, dynamic> _snapshot({
  String code = '482913',
  String host = 'u1',
  int seats = 3,
  bool late = true,
  String? match,
}) => {
  'ok': true,
  'snapshot': {
    'room': {
      'id': 'r1',
      'code': code,
      'hostUserId': host,
      'currentMatchId': match,
      'status': match == null ? 'OPEN' : 'IN_MATCH',
      'settings': {'maxPlayers': seats, 'allowLateJoin': late},
    },
    'players': [
      {'userId': 'u1', 'name': 'Mona', 'role': host == 'u1' ? 'HOST' : 'PLAYER'},
      {'userId': 'u2', 'name': 'Omar', 'role': host == 'u2' ? 'HOST' : 'PLAYER'},
    ],
    'me': {'role': host == 'u1' ? 'HOST' : 'PLAYER'},
  },
};

/// When the phone of the player who made a room has its code on the air.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeGameSocket socket;
  late FakeNearbyRadio radio;
  late ProviderContainer container;
  late ProviderSubscription<NearbyShareStatus> lobby;

  NearbyShareStatus status() => container.read(nearbyShareProvider('r1'));

  Future<void> start({
    Map<String, dynamic>? snapshot,
    bool made = true,
    bool flag = true,
    NearbyAccess access = NearbyAccess.ready,
    Map<String, Object> prefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final store = await Prefs.load();
    socket = FakeGameSocket();
    radio = FakeNearbyRadio(share: access);
    socket.acks['room:join'] = (_) => AckOk(snapshot ?? _snapshot());
    container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(store),
        gameSocketProvider.overrideWithValue(socket),
        nearbyRadioProvider.overrideWithValue(radio),
        featureFlagsControllerProvider.overrideWithBuild(
          (_, _) => FeatureFlags({FlagKeys.rooms: true, FlagKeys.nearbyRooms: flag}),
        ),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await socket.closeEvents();
    });
    if (made) container.read(createdRoomsProvider.notifier).add('r1');
    lobby = container.listen(nearbyShareProvider('r1'), (_, _) {});
    await container.read(roomControllerProvider('r1').notifier).join();
    await flush();
    await flush();
  }

  Future<void> event(String name, Map<String, dynamic> data) async {
    socket.push(name, {'roomId': 'r1', ...data});
    await flush();
    await flush();
  }

  test('on the air from the moment the maker is in the lobby, until the lobby goes', () async {
    await start();
    expect(status(), NearbyShareStatus.on);
    expect(radio.onAir, '482913');
    lobby.close();
    await flush();
    expect(radio.onAir, isNull);
  });

  test('a room made on another phone, or hosted by someone else, is never sent', () async {
    await start(made: false);
    expect((status(), radio.shared.length), (NearbyShareStatus.hidden, 0));
    await start(snapshot: _snapshot(host: 'u2'));
    expect((status(), radio.shared.length), (NearbyShareStatus.hidden, 0));
  });

  test('a letter code, the flag off and a phone that cannot hide the switch', () async {
    await start(snapshot: _snapshot(code: 'ABCD12'));
    expect((status(), radio.shared.length), (NearbyShareStatus.hidden, 0));
    await start(flag: false);
    expect((status(), radio.shared.length), (NearbyShareStatus.hidden, 0));
    await start(access: NearbyAccess.unsupported);
    expect((status(), radio.shared.length), (NearbyShareStatus.hidden, 0));
  });

  test('off the air while the room is full, and back when a seat is free', () async {
    await start();
    await event('room:player_joined', {
      'player': {'userId': 'u3', 'name': 'Salma', 'role': 'PLAYER'},
    });
    expect((status(), radio.onAir), (NearbyShareStatus.waiting, null));
    await event('room:player_left', {'userId': 'u3'});
    expect((status(), radio.onAir), (NearbyShareStatus.on, '482913'));
  });

  test('a game that takes nobody late stops it until the game is over', () async {
    await start(snapshot: _snapshot(late: false));
    expect(radio.onAir, '482913');
    await event('match:pending', {'matchId': 'm1'});
    expect((status(), radio.onAir), (NearbyShareStatus.waiting, null));
    await event('match:phase', {'matchId': 'm1', 'phase': 'QUESTION'});
    expect(radio.onAir, isNull);
    await event('match:phase', {'matchId': 'm1', 'phase': 'ENDED'});
    expect((status(), radio.onAir), (NearbyShareStatus.on, '482913'));
    await event('match:pending', {'matchId': 'm2'});
    expect(radio.onAir, isNull);
  });

  test('a game with late joining keeps it on', () async {
    await start();
    await event('match:pending', {'matchId': 'm1'});
    expect((status(), radio.onAir), (NearbyShareStatus.on, '482913'));
  });

  test('the room closing, the maker leaving and a new host each end it', () async {
    await start();
    await event('room:closed', {});
    expect((status(), radio.onAir), (NearbyShareStatus.hidden, null));

    await start();
    await container.read(roomControllerProvider('r1').notifier).leave();
    await flush();
    expect((status(), radio.onAir), (NearbyShareStatus.hidden, null));

    await start();
    await event('room:host_changed', {'hostUserId': 'u2'});
    expect((status(), radio.onAir), (NearbyShareStatus.hidden, null));
  });

  test('the switch stops it, and stays off for the next room', () async {
    await start();
    await container.read(nearbyWantedProvider(NearbyUse.share).notifier).set(on: false);
    await flush();
    expect((status(), radio.onAir), (NearbyShareStatus.off, null));
    expect(container.read(prefsProvider).nearbyWanted('share'), isFalse);
    expect(container.read(prefsProvider).nearbyWanted('find'), isTrue);

    await start(prefs: {'nearby_wanted_share': false});
    expect((status(), radio.shared.length), (NearbyShareStatus.off, 0));
  });

  test('asks for nothing by itself, and a refusal sends nothing', () async {
    await start(access: NearbyAccess.ask);
    expect(status(), NearbyShareStatus.ask);
    expect((radio.requests.length, radio.shared.length), (0, 0));
    radio.answer = NearbyAccess.blocked;
    await container.read(nearbyPermissionProvider(NearbyUse.share).notifier).request();
    await flush();
    expect((status(), radio.shared.length), (NearbyShareStatus.blocked, 0));
  });

  test('Bluetooth going off and on is followed', () async {
    await start();
    radio.set(NearbyUse.share, NearbyAccess.off);
    await flush();
    await flush();
    expect((status(), radio.onAir), (NearbyShareStatus.bluetoothOff, null));
    radio.set(NearbyUse.share, NearbyAccess.ready);
    await flush();
    await flush();
    expect((status(), radio.onAir), (NearbyShareStatus.on, '482913'));
  });

  test('a phone that refuses to broadcast says so', () async {
    await start();
    radio.refuses = true;
    await container.read(nearbyWantedProvider(NearbyUse.share).notifier).set(on: false);
    await flush();
    await container.read(nearbyWantedProvider(NearbyUse.share).notifier).set(on: true);
    status();
    await flush();
    expect(status(), NearbyShareStatus.failed);
  });

  test('coming back to the app puts it on the air again: an iPhone dropped it', () async {
    await start();
    expect(radio.shared, hasLength(1));
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(binding.handleAppLifecycleStateChanged);
    await flush();
    expect(radio.shared, ['482913', '482913']);
    expect(radio.onAir, '482913');
  });
}
