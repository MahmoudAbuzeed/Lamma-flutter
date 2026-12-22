import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/party_home.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';
import '../../helpers/ui_fixtures.dart';

class _Rooms extends Mock implements RoomsRepository;

LobbyRoom _room(String id, String title, LobbyAccess access, {bool public = false}) => LobbyRoom(
  id: id,
  title: title,
  visibility: public ? 'PUBLIC' : 'PRIVATE',
  code: public ? '482913' : null,
  members: 2,
  host: const RequestUser(id: 'u9', name: 'Sara'),
  access: access,
);

void main() {
  late _Rooms rooms;
  late int lobbyReads;

  setUp(() {
    rooms = _Rooms();
    lobbyReads = 0;
    when(() => rooms.requestJoin(any())).thenAnswer((_) async {});
    when(() => rooms.cancelJoinRequest(any())).thenAnswer((_) async {});
  });

  Future<NavLog> pumpHome(
    WidgetTester tester, {
    required List<LobbyRoom> lobby,
    bool lobbyOn = true,
    List<RoomSummary> public = const [],
  }) => pumpScreen(
    tester,
    const CustomScrollView(slivers: [PartyHome()]),
    overrides: [
      roomsRepositoryProvider.overrideWithValue(rooms),
      myRoomsProvider.overrideWith((ref) async => const []),
      publicRoomsProvider.overrideWith((ref) async => Paged(items: public)),
      lobbyRoomsProvider.overrideWith((ref) async {
        lobbyReads++;
        return Paged(items: lobby);
      }),
      dailyProvider.overrideWith((ref) async => dailyFixture),
      friendsProvider.overrideWith((ref) async => friendsFixture),
      friendRequestsProvider.overrideWith((ref) async => requestsFixture),
      flagProvider(FlagKeys.roomLobby).overrideWithValue(lobbyOn),
      flagProvider(FlagKeys.aflam).overrideWithValue(false),
    ],
  );

  LammaButton button(WidgetTester tester, String id) =>
      tester.widget<LammaButton>(find.byKey(ValueKey('lobby-$id')));

  testWidgets('a room can be reported from outside, not one I am in', (tester) async {
    await pumpHome(
      tester,
      lobby: [
        _room('p1', 'Open table', LobbyAccess.open, public: true),
        _room('r2', 'Family night', LobbyAccess.request),
      ],
    );
    final report = find.byKey(const ValueKey('lobby-report-r2'));
    await scrollTo(tester, report);
    expect(find.byKey(const ValueKey('lobby-report-p1')), findsOneWidget);
    await tester.tap(report);
    await tester.pumpAndSettle();
    expect(find.text('Harassment'), findsOneWidget);
  });

  testWidgets('lists public and private rooms with what each lets me do', (tester) async {
    await pumpHome(
      tester,
      lobby: [
        _room('p1', 'Open table', LobbyAccess.open, public: true),
        _room('r2', 'Family night', LobbyAccess.request),
        _room('r3', 'Cousins', LobbyAccess.pending),
        _room('r4', 'Office', LobbyAccess.rejected),
        _room('r5', 'Approved one', LobbyAccess.approved),
        _room('r6', 'Mine already', LobbyAccess.member),
      ],
    );
    await scrollTo(tester, find.text('Office'));
    expect(find.text('Rooms'), findsOneWidget);
    expect(button(tester, 'p1').label, 'Join');
    expect(button(tester, 'r2').label, 'Ask to join');
    expect(button(tester, 'r3').label, 'Cancel request');
    expect(button(tester, 'r4').label, 'Declined');
    expect(button(tester, 'r4').onPressed, isNull);
    expect(button(tester, 'r5').label, 'Join');
    // A room I am in shows under my own rooms, not here.
    expect(find.text('Mine already'), findsNothing);
  });

  testWidgets('a public room and an approved one open straight away', (tester) async {
    final nav = await pumpHome(
      tester,
      lobby: [
        _room('p1', 'Open table', LobbyAccess.open, public: true),
        _room('r5', 'Approved one', LobbyAccess.approved),
      ],
    );
    await scrollTo(tester, find.byKey(const ValueKey('lobby-r5')));
    await tester.tap(find.byKey(const ValueKey('lobby-p1')));
    await settle(tester);
    expect(nav, ['/room/p1']);
    verifyNever(() => rooms.requestJoin(any()));
  });

  testWidgets('asking sends the request and reads the list again', (tester) async {
    await pumpHome(tester, lobby: [_room('r2', 'Family night', LobbyAccess.request)]);
    await scrollTo(tester, find.byKey(const ValueKey('lobby-r2')));
    final before = lobbyReads;
    await tester.tap(find.byKey(const ValueKey('lobby-r2')));
    await settle(tester);
    verify(() => rooms.requestJoin('r2')).called(1);
    expect(lobbyReads, greaterThan(before));
    expect(find.text("Your request went to the room's host"), findsOneWidget);
  });

  testWidgets('a waiting request can be taken back', (tester) async {
    await pumpHome(tester, lobby: [_room('r3', 'Cousins', LobbyAccess.pending)]);
    await scrollTo(tester, find.byKey(const ValueKey('lobby-r3')));
    await tester.tap(find.byKey(const ValueKey('lobby-r3')));
    await settle(tester);
    verify(() => rooms.cancelJoinRequest('r3')).called(1);
    verifyNever(() => rooms.requestJoin(any()));
  });

  testWidgets('with the flag off the list stays hidden and public rooms show as before', (
    tester,
  ) async {
    await pumpHome(
      tester,
      lobbyOn: false,
      lobby: [_room('r2', 'Family night', LobbyAccess.request)],
      public: const [RoomSummary(id: 'p9', code: '111222', title: 'Old public list')],
    );
    expect(find.text('Family night'), findsNothing);
    expect(lobbyReads, 0);
    await scrollTo(tester, find.text('Old public list'));
    expect(find.text('Old public list'), findsOneWidget);
  });
}
