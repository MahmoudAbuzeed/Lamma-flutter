import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_player_sheet.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/social_models.dart';

import '../../helpers/pump_screen.dart';

/// A joined room where I am u1 and the host is h1, or I host it myself.
class _Room extends RoomController {
  _Room({required this.host});

  final bool host;

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState.fromJson({
      'room': {'id': 'r1', 'code': 'ABCD', 'hostUserId': host ? 'u1' : 'h1'},
      'players': [
        {'userId': 'h1', 'name': 'Host', 'role': host ? 'PLAYER' : 'HOST'},
        {'userId': 'u1', 'name': 'Mona', 'role': host ? 'HOST' : 'PLAYER'},
        {'userId': 'u2', 'name': 'Omar'},
      ],
      'me': {'role': host ? 'HOST' : 'PLAYER'},
    }),
  );
}

/// The block list without the server: a block lands at once.
class _Blocked extends BlockedUsers {
  final blocked = <String>[];

  @override
  Future<List<Friend>> build() async => const [];

  @override
  Future<void> block(Friend user) async {
    blocked.add(user.id);
    state = AsyncData([user, ...?state.value]);
  }

  @override
  Future<void> unblock(String userId) async {
    blocked.remove(userId);
    state = AsyncData([...?state.value?.where((f) => f.id != userId)]);
  }
}

Future<_Blocked> _open(WidgetTester tester, {required bool host, String userId = 'u2'}) async {
  final blocked = _Blocked();
  await pumpScreen(
    tester,
    Consumer(
      builder: (context, ref, _) => TextButton(
        onPressed: () => showRoomPlayerSheet(context, ref, roomId: 'r1', userId: userId),
        child: const Text('open'),
      ),
    ),
    overrides: [
      roomControllerProvider('r1').overrideWith(() => _Room(host: host)),
      blockedUsersProvider.overrideWith(() => blocked),
    ],
  );
  await tester.tap(find.text('open'));
  await settle(tester);
  return blocked;
}

void main() {
  testWidgets('any player can report or block another; only the host gets the host rows', (
    tester,
  ) async {
    await _open(tester, host: false);
    expect(find.text('Omar'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Block'), findsOneWidget);
    expect(find.text('Remove from room'), findsNothing);
  });

  testWidgets('the host keeps kick beside report and block', (tester) async {
    await _open(tester, host: true);
    expect(find.text('Remove from room'), findsOneWidget);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Block'), findsOneWidget);
  });

  testWidgets('blocking asks first, then blocks and says so', (tester) async {
    final blocked = await _open(tester, host: false);
    await tester.tap(find.text('Block'));
    await settle(tester);
    expect(find.text('Block Omar?'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Block'));
    await settle(tester);
    expect(blocked.blocked, ['u2']);
    expect(find.text('Omar is blocked'), findsOneWidget);

    // Opened again, the sheet offers to take it back.
    await tester.tap(find.text('open'));
    await settle(tester);
    await tester.tap(find.text('Unblock'));
    await settle(tester);
    expect(blocked.blocked, isEmpty);
  });

  testWidgets('cancelling the question blocks no one', (tester) async {
    final blocked = await _open(tester, host: false);
    await tester.tap(find.text('Block'));
    await settle(tester);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(blocked.blocked, isEmpty);
  });

  testWidgets('there is nothing to open about myself', (tester) async {
    await _open(tester, host: false, userId: 'u1');
    expect(find.text('Report'), findsNothing);
  });
}
