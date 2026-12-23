import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/pinned_rooms.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Rooms extends Mock implements RoomsRepository;

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

/// u1 is me ([memberAuth]); the ack is what `room:join` answers.
Map<String, dynamic> _joined({bool host = true, String? owner, String? title}) => {
  'ok': true,
  'snapshot': {
    'room': {
      'id': 'r1',
      'code': '123456',
      'title': title,
      'hostUserId': host ? 'u1' : 'u2',
      'ownerUserId': owner,
      'settings': {'maxPlayers': 8},
    },
    'players': [
      {'userId': 'u1', 'name': 'Mona Adel', 'role': host ? 'HOST' : 'PLAYER'},
      {'userId': 'u2', 'name': 'Omar', 'role': host ? 'PLAYER' : 'HOST'},
    ],
    'me': {'role': host ? 'HOST' : 'PLAYER'},
  },
  'match': null,
};

void main() {
  late _Rooms rooms;
  late FakeGameSocket socket;

  setUp(() {
    rooms = _Rooms();
    socket = FakeGameSocket();
    when(() => rooms.mine()).thenAnswer((_) async => const []);
  });
  tearDown(() => socket.closeEvents());

  Future<void> lobby(WidgetTester tester, Map<String, dynamic> ack, {Locale locale = en}) async {
    socket.acks['room:join'] = (_) => AckOk(ack);
    await pumpScreen(
      tester,
      const RoomLobbyScreen(roomId: 'r1'),
      locale: locale,
      socket: socket,
      overrides: [
        roomsRepositoryProvider.overrideWithValue(rooms),
        callControllerProvider('r1').overrideWith(_Call.new),
        entitlementsProvider.overrideWith((ref) async => const Entitlements()),
      ],
    );
    await settle(tester);
  }

  Finder menuButton() => find.byWidgetPredicate((w) => w is PopupMenuButton);

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(menuButton());
    await settle(tester);
  }

  group('in the lobby', () {
    testWidgets('the host pins the room under a name, and can call the others at once', (
      tester,
    ) async {
      when(() => rooms.pin('r1', title: any(named: 'title'))).thenAnswer(
        (_) async => const RoomState(
          room: Room(id: 'r1', title: 'Thursday crew', ownerUserId: 'u1'),
        ),
      );
      await lobby(tester, _joined());
      expect(find.byKey(const ValueKey('call-players')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('pin-room')));
      await settle(tester);
      // A room with no name is offered its owner's.
      expect(find.text('Mona Adel’s room'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '  ');
      await settle(tester);
      expect(
        tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Pin the room')).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), ' Thursday crew ');
      await settle(tester);
      await tester.tap(find.widgetWithText(LammaButton, 'Pin the room'));
      await settle(tester);

      verify(() => rooms.pin('r1', title: 'Thursday crew')).called(1);
      expect(find.text('Thursday crew'), findsOneWidget);
      expect(find.text('Pinned room'), findsOneWidget);
      expect(find.byKey(const ValueKey('call-players')), findsOneWidget);
    });

    testWidgets('a refused pin says why and leaves the room as it was', (tester) async {
      when(() => rooms.pin('r1', title: any(named: 'title'))).thenThrow(
        const ApiHttpError(
          ErrorEnvelope(
            statusCode: 409,
            code: 'PINNED_ROOMS_LIMIT',
            message: 'You can pin 3 rooms.',
          ),
        ),
      );
      await lobby(tester, _joined(title: 'Ours'));
      await tester.tap(find.byKey(const ValueKey('pin-room')));
      await settle(tester);
      await tester.tap(find.widgetWithText(LammaButton, 'Pin the room'));
      await settle(tester);
      expect(find.text('You can pin 3 rooms.'), findsOneWidget);
      expect(find.byKey(const ValueKey('pin-room')), findsOneWidget);
    });

    testWidgets('someone else’s plain room says nothing about pinning', (tester) async {
      await lobby(tester, _joined(host: false));
      expect(find.byKey(const ValueKey('pin-room')), findsNothing);
      expect(find.byType(PinnedRoomCard), findsNothing);
    });

    testWidgets('calling the players says how many heard, then waits', (tester) async {
      when(() => rooms.call('r1')).thenAnswer(
        (_) async => RoomCall(
          notified: 2,
          away: 3,
          nextCallAt: DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch,
        ),
      );
      await lobby(tester, _joined(host: false, owner: 'u2', title: 'Crew'));
      expect(find.text('Omar’s room'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('call-players')));
      await settle(tester);
      expect(find.text('2 players were told'), findsOneWidget);
      final button = tester.widget<LammaButton>(find.byKey(const ValueKey('call-players')));
      expect(button.onPressed, isNull);
      expect(button.label, 'Call again in 10 min');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a call that told nobody can be made again', (tester) async {
      when(() => rooms.call('r1')).thenAnswer((_) async => const RoomCall());
      await lobby(tester, _joined(owner: 'u1'));
      await tester.tap(find.byKey(const ValueKey('call-players')));
      await settle(tester);
      expect(find.text('Nobody is away to call. Send your friends the code'), findsOneWidget);
      expect(
        tester.widget<LammaButton>(find.byKey(const ValueKey('call-players'))).onPressed,
        isNotNull,
      );
    });

    testWidgets('a call another player just made starts the same wait here', (tester) async {
      when(() => rooms.call('r1')).thenThrow(
        const ApiHttpError(
          ErrorEnvelope(
            statusCode: 409,
            code: 'ROOM_CALL_COOLDOWN',
            message: 'Everyone was called a moment ago.',
            params: {'minutes': 4, 'seconds': 200},
          ),
        ),
      );
      await lobby(tester, _joined(owner: 'u1'));
      await tester.tap(find.byKey(const ValueKey('call-players')));
      await settle(tester);
      expect(find.text('Everyone was called a moment ago.'), findsOneWidget);
      expect(find.text('Call again in 4 min'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('its owner renames, unpins and closes it; whoever runs it for now does not', (
      tester,
    ) async {
      when(() => rooms.rename('r1', any())).thenAnswer((_) async => 'New name');
      when(() => rooms.unpin('r1')).thenAnswer((_) async => false);
      await lobby(tester, _joined(host: false, owner: 'u1', title: 'Crew'));
      await openMenu(tester);
      expect(find.text('Close room'), findsOneWidget);
      await tester.tap(find.text('Rename the room'));
      await settle(tester);
      await tester.enterText(find.byType(TextField), 'New name');
      await settle(tester);
      await tester.tap(find.widgetWithText(LammaButton, 'Save'));
      await settle(tester);
      expect(find.text('New name'), findsOneWidget);

      await openMenu(tester);
      await tester.tap(find.text('Unpin the room'));
      await settle(tester);
      expect(find.text('Unpin the room?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Unpin the room'));
      await settle(tester);
      verify(() => rooms.unpin('r1')).called(1);
      expect(find.text('Pinned room'), findsNothing);
    });

    testWidgets('a player who hosts someone’s pinned room can only take it off their home', (
      tester,
    ) async {
      when(() => rooms.forget('r1')).thenAnswer((_) async {});
      await lobby(tester, _joined(owner: 'u9', title: 'Crew'));
      await openMenu(tester);
      for (final no in ['Rename the room', 'Unpin the room', 'Close room']) {
        expect(find.text(no), findsNothing);
      }
      await tester.tap(find.text('Remove from my Home'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Remove from my Home'));
      await settle(tester);
      verify(() => rooms.forget('r1')).called(1);
    });

    testWidgets('a new name and a pin made elsewhere show at once (ar)', (tester) async {
      await lobby(tester, _joined(host: false), locale: arEG);
      socket.push('room:info_changed', {'title': 'قعدة الخميس', 'ownerUserId': 'u2'});
      await settle(tester);
      expect(find.text('قعدة الخميس'), findsOneWidget);
      expect(find.text('بتاع Omar'), findsOneWidget);
      expect(find.text('نادي الناس'), findsOneWidget);
    });
  });

  group('on Home', () {
    const empty = RoomSummary(
      id: 'p1',
      code: '111111',
      title: 'Crew',
      ownerUserId: 'u1',
      seated: false,
    );
    const busy = RoomSummary(
      id: 'p2',
      code: '222222',
      title: 'Cousins',
      ownerUserId: 'u7',
      members: 3,
      connected: 2,
    );

    Future<NavLog> section(WidgetTester tester, List<RoomSummary> list) => pumpScreen(
      tester,
      SingleChildScrollView(child: PinnedRoomsSection(rooms: list)),
      overrides: [roomsRepositoryProvider.overrideWithValue(rooms)],
    );

    testWidgets('each says its name and who is in it, and a tap goes in', (tester) async {
      final nav = await section(tester, const [empty, busy]);
      expect(find.text('Nobody in it now'), findsOneWidget);
      expect(find.text('2 players in it now'), findsOneWidget);
      // The crown is the owner's, whoever hosts today.
      expect(find.byType(LammaEmoji), findsOneWidget);
      await tester.tap(find.text('Crew'));
      await settle(tester);
      expect(nav, [Routes.room('p1')]);
    });

    testWidgets('mine is unpinned, another’s is forgotten, each after a question', (tester) async {
      when(() => rooms.unpin(any())).thenAnswer((_) async => true);
      when(() => rooms.forget(any())).thenAnswer((_) async {});
      await section(tester, const [empty, busy]);
      await tester.tap(find.byKey(const ValueKey('pinned-menu-p1')));
      await settle(tester);
      await tester.tap(find.text('Unpin the room'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await settle(tester);
      verifyNever(() => rooms.unpin(any()));

      await tester.tap(find.byKey(const ValueKey('pinned-menu-p2')));
      await settle(tester);
      await tester.tap(find.text('Remove from my Home'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'Remove from my Home'));
      await settle(tester);
      verify(() => rooms.forget('p2')).called(1);
    });

    testWidgets('three show, and the rest on a tap', (tester) async {
      await section(tester, [
        for (var i = 1; i <= 5; i++) empty.copyWith(id: 'p$i', title: 'Room $i'),
      ]);
      expect(find.text('Room 3'), findsOneWidget);
      expect(find.text('Room 4'), findsNothing);
      await tester.tap(find.text('See all'));
      await settle(tester);
      expect(find.text('Room 5'), findsOneWidget);
      expect(find.text('See all'), findsNothing);
    });
  });
}
