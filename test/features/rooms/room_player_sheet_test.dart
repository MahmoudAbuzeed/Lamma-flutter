import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_player_sheet.dart';
import 'package:lamma/features/social/data/head_to_head_repository.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/features/social/domain/head_to_head.dart';
import 'package:lamma/features/social/domain/social_models.dart';
import 'package:mocktail/mocktail.dart';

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

/// The record with whoever is asked about: 4 wins to 2. With [fails] the
/// read does not come back.
class _Records extends Mock implements HeadToHeadRepository {
  _Records({this.fails = false});

  final bool fails;

  @override
  Future<HeadToHead> get(String userId) async => fails
      ? throw StateError('offline')
      : HeadToHead(
          user: Friend(id: userId, name: 'Omar'),
          record: const HeadToHeadRecord(played: 6, wins: 4, losses: 2),
        );
}

late NavLog _nav;

Future<_Blocked> _open(
  WidgetTester tester, {
  required bool host,
  String userId = 'u2',
  bool recordFails = false,
}) async {
  final blocked = _Blocked();
  _nav = await pumpScreen(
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
      headToHeadRepositoryProvider.overrideWithValue(_Records(fails: recordFails)),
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

  testWidgets('the score between us is on the sheet, mine first, and opens the record', (
    tester,
  ) async {
    await _open(tester, host: false);
    expect(find.text('Score between you'), findsOneWidget);
    expect(find.text('4 : 2'), findsOneWidget);
    await tester.tap(find.text('Score between you'));
    await settle(tester);
    expect(_nav, [Routes.headToHeadWith('u2')]);
  });

  testWidgets('a score that cannot be read leaves the row and the rest of the sheet', (
    tester,
  ) async {
    await _open(tester, host: true, recordFails: true);
    expect(find.text('Score between you'), findsOneWidget);
    expect(find.textContaining(' : '), findsNothing);
    expect(find.text('Report'), findsOneWidget);
    expect(find.text('Remove from room'), findsOneWidget);
  });

  testWidgets('there is nothing to open about myself', (tester) async {
    await _open(tester, host: false, userId: 'u1');
    expect(find.text('Report'), findsNothing);
  });
}
