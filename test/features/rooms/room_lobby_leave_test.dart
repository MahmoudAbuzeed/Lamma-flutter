import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';

import '../../helpers/pump_screen.dart';

/// A room whose server never answers `room:leave`.
class _SlowRoom extends RoomController {
  final leaving = Completer<void>();
  final calls = <String>[];

  @override
  RoomSession build(String roomId) => const RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(
        id: 'r1',
        code: 'ABCD12',
        settings: RoomSettings(nextQuizId: 'q1'),
      ),
      players: [RoomPlayer(userId: 'u1', name: 'Mona Adel', role: 'HOST')],
      me: {'role': 'HOST'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<void> leave() {
    calls.add('leave');
    return leaving.future;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

const _classic = Mode(id: 'classic', slug: 'classic', name: 'Classic');

void main() {
  testWidgets('leaving goes at once, even before the server answers, and from a lobby '
      'with nothing under it', (tester) async {
    final room = _SlowRoom();
    final nav = await pumpScreen(
      tester,
      const RoomLobbyScreen(roomId: 'r1'),
      overrides: [
        roomControllerProvider('r1').overrideWith(() => room),
        callControllerProvider('r1').overrideWith(_Call.new),
        entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        quizDetailProvider('q1').overrideWith(
          (ref) async => const QuizDetail(
            card: QuizCard(id: 'q1', title: 'Flags', format: QuizFormat.classic, itemCount: 10),
          ),
        ),
        modeByRefProvider('classic').overrideWith((ref) async => _classic),
        modesProvider(format: 'CLASSIC').overrideWith((ref) async => const [_classic]),
      ],
    );

    // The system back gesture: the lobby's PopScope turns it into leaving the room.
    await tester.binding.handlePopRoute();
    await settle(tester);

    expect(room.calls, ['leave']);
    expect(nav, [Routes.home]);
    expect(tester.takeException(), isNull);
  });
}
