import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/features/nearby/data/nearby_access.dart';
import 'package:lamma/features/nearby/data/nearby_memory.dart';
import 'package:lamma/features/nearby/data/nearby_radio.dart';
import 'package:lamma/features/nearby/data/nearby_rooms.dart';
import 'package:lamma/features/nearby/domain/nearby_room.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_nearby_radio.dart';
import '../../helpers/pump_screen.dart';

class _Rooms extends Mock implements RoomsRepository;

const _gone = ApiHttpError(ErrorEnvelope(statusCode: 404, code: 'ROOM_NOT_FOUND', message: ''));

RoomState _room(String code, {String status = 'OPEN', String host = 'h'}) => RoomState(
  room: Room(id: 'room-$code', code: code, status: status, hostUserId: host),
  players: [RoomPlayer(userId: host, name: 'Omar', role: 'HOST')],
);

/// What the phone hears, checked with the server, as a screen sees it.
void main() {
  late _Rooms rooms;
  late FakeNearbyRadio radio;
  late WidgetRef ref;
  late List<NearbyRoom> found;
  late List<NearbyRoom> offers;

  setUp(() {
    rooms = _Rooms();
    radio = FakeNearbyRadio();
    when(() => rooms.byCode(any())).thenThrow(_gone);
  });

  void server(String code, RoomState Function() room) =>
      when(() => rooms.byCode(code)).thenAnswer((_) async => room());

  Future<void> listen(WidgetTester tester, {Map<String, Object> prefs = const {}}) => pumpScreen(
    tester,
    Consumer(
      builder: (_, r, _) {
        ref = r;
        found = r.watch(nearbyRoomsProvider);
        offers = r.watch(nearbyOffersProvider);
        return const SizedBox();
      },
    ),
    prefs: prefs,
    overrides: [
      nearbyRadioProvider.overrideWithValue(radio),
      roomsRepositoryProvider.overrideWithValue(rooms),
    ],
  );

  Future<void> wait(WidgetTester tester, {int ticks = 1}) async {
    for (var i = 0; i < ticks; i++) {
      await tester.pump(NearbyRooms.tick);
    }
    await tester.pump();
  }

  Future<void> hear(WidgetTester tester, String code) async {
    radio.hear(code);
    await tester.pump();
    await tester.pump();
  }

  testWidgets('an open room shows, a closed or unknown one never does', (tester) async {
    server('482913', () => _room('482913'));
    server('555555', () => _room('555555', status: 'CLOSED'));
    await listen(tester);
    await hear(tester, '482913');
    await hear(tester, '555555');
    await hear(tester, '999999');
    expect([for (final r in found) r.code], ['482913']);
    expect([for (final r in offers) r.code], ['482913']);
  });

  testWidgets('a room that closes, and one whose phone goes quiet, leave the list', (tester) async {
    var open = true;
    when(() => rooms.byCode('482913')).thenAnswer((_) async {
      if (!open) throw _gone;
      return _room('482913');
    });
    await listen(tester);
    await hear(tester, '482913');
    expect(found, hasLength(1));
    open = false;
    for (var i = 0; i < 7; i++) {
      await hear(tester, '482913');
      await wait(tester);
    }
    expect(found, isEmpty);

    open = true;
    server('111111', () => _room('111111'));
    await hear(tester, '111111');
    expect([for (final r in found) r.code], ['111111']);
    await wait(tester, ticks: 5);
    expect(found, isEmpty);
  });

  testWidgets('no connection hides what was never checked and keeps what was', (tester) async {
    var up = true;
    when(() => rooms.byCode('482913')).thenAnswer((_) async {
      if (!up) throw const ApiNetworkError();
      return _room('482913');
    });
    when(() => rooms.byCode('222222')).thenThrow(const ApiNetworkError());
    await listen(tester);
    await hear(tester, '482913');
    await hear(tester, '222222');
    up = false;
    for (var i = 0; i < 8; i++) {
      await hear(tester, '482913');
      await wait(tester);
    }
    expect([for (final r in found) r.code], ['482913']);
  });

  testWidgets('a phone making codes up cannot make the app ask without end', (tester) async {
    await listen(tester);
    for (var i = 0; i < 60; i++) {
      radio.hear('${700000 + i}');
    }
    await tester.pump();
    await tester.pump();
    verify(() => rooms.byCode(any())).called(NearbyRooms.mostCodes);
    await wait(tester);
    verifyNever(() => rooms.byCode(any()));
  });

  testWidgets('closing the card settles those rooms, a new one is still offered', (tester) async {
    for (final code in ['482913', '111111']) {
      server(code, () => _room(code));
    }
    await listen(tester);
    await hear(tester, '482913');
    ref.read(settledRoomsProvider.notifier).add(['room-482913']);
    await tester.pump();
    expect(offers, isEmpty);
    expect(found, hasLength(1));
    await hear(tester, '111111');
    expect([for (final r in offers) r.code], ['111111']);
  });

  testWidgets('a room settled half a day ago can be offered again', (tester) async {
    int ago(Duration d) => DateTime.now().subtract(d).millisecondsSinceEpoch;
    server('482913', () => _room('482913'));
    server('111111', () => _room('111111'));
    await listen(
      tester,
      prefs: {
        'settled_rooms': [
          'room-482913|${ago(const Duration(hours: 13))}',
          'room-111111|${ago(const Duration(hours: 1))}',
          'nonsense',
        ],
      },
    );
    await hear(tester, '482913');
    await hear(tester, '111111');
    expect([for (final r in offers) r.code], ['482913']);
  });

  testWidgets('nothing is heard before the phone allows it, or with the switch off', (
    tester,
  ) async {
    radio = FakeNearbyRadio(find: NearbyAccess.ask);
    await listen(tester);
    expect((radio.scans, radio.requests.length), (0, 0));
    await ref.read(nearbyPermissionProvider(NearbyUse.find).notifier).request();
    await tester.pump();
    expect(radio.scanning, isTrue);
    await ref.read(nearbyWantedProvider(NearbyUse.find).notifier).set(on: false);
    await tester.pump();
    expect(radio.scanning, isFalse);
  });

  testWidgets('Bluetooth going off stops it and empties the list', (tester) async {
    server('482913', () => _room('482913'));
    await listen(tester);
    await hear(tester, '482913');
    radio.set(NearbyUse.find, NearbyAccess.off);
    await tester.pump();
    await tester.pump();
    expect((radio.scanning, found.length), (false, 0));
    radio.set(NearbyUse.find, NearbyAccess.ready);
    await tester.pump();
    await tester.pump();
    expect(radio.scanning, isTrue);
  });

  testWidgets('leaving the app stops listening, coming back starts again', (tester) async {
    server('482913', () => _room('482913'));
    await listen(tester);
    await hear(tester, '482913');
    [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
    expect((radio.scanning, ref.read(nearbyRoomsProvider).length), (false, 0));
    [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);
    await tester.pump();
    expect((radio.scanning, found.length), (true, 0));
  });

  testWidgets('a scan the phone drops is tried again, not at once', (tester) async {
    await listen(tester);
    radio.failScan();
    await tester.pump();
    expect((radio.scanning, radio.scans), (false, 1));
    await tester.pump(const Duration(seconds: 31));
    expect((radio.scanning, radio.scans), (true, 2));
  });
}
