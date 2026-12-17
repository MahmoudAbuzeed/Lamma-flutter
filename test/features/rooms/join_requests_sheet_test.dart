import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/join_requests_sheet.dart';

import '../../helpers/pump_screen.dart';

/// A private room I host, with two players waiting; decisions land at once.
class _Room extends RoomController {
  final decided = <(String, bool)>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState.fromJson({
      'room': {'id': 'r1', 'code': '482913', 'hostUserId': 'u1'},
      'players': [
        {'userId': 'u1', 'name': 'Mona', 'role': 'HOST'},
      ],
      'me': {'role': 'HOST'},
      'joinRequests': [
        {
          'id': 'q1',
          'user': {'id': 'u5', 'name': 'Omar'},
        },
        {
          'id': 'q2',
          'user': {'id': 'u6', 'name': 'Laila'},
        },
      ],
    }),
  );

  @override
  Future<void> refreshJoinRequests() async {}

  @override
  Future<void> decideJoinRequest(String requestId, {required bool approve}) async {
    decided.add((requestId, approve));
    final s = state.state!;
    state = state.copyWith(
      state: s.copyWith(joinRequests: [...s.joinRequests.where((r) => r.id != requestId)]),
    );
  }
}

void main() {
  testWidgets('the host sees how many wait, and lets one in and turns one away', (tester) async {
    final room = _Room();
    await pumpScreen(
      tester,
      const JoinRequestsButton(roomId: 'r1'),
      overrides: [roomControllerProvider('r1').overrideWith(() => room)],
    );
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('join-requests')));
    await settle(tester);
    expect(find.text('Omar'), findsOneWidget);
    expect(find.text('Laila'), findsOneWidget);

    await tester.tap(find.byTooltip('Let in').first);
    await settle(tester);
    await tester.tap(find.byTooltip('Turn away').first);
    await settle(tester);
    expect(room.decided, [('q1', true), ('q2', false)]);
    expect(find.text('No requests right now'), findsOneWidget);
  });
}
