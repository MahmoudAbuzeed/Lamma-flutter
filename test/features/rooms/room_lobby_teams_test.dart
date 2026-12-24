import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/features/rooms/presentation/team_sides.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fixtures.dart';
import '../../helpers/pump_screen.dart';

const _names = ['Mona Adel', 'Omar', 'Sara', 'Ali'];
final _teams = officialMode('teams', formats: ['CLASSIC']);

/// A room set up for a Teams game: u1 is the player under test.
class _Room extends RoomController {
  _Room({
    this.host = true,
    this.teams = const {'u1': 0, 'u2': 0, 'u3': 1},
    this.info = const [
      TeamInfo(team: 0, captainId: 'u1'),
      TeamInfo(team: 1, name: 'Sharks', captainId: 'u3'),
    ],
    this.players = 4,
  });

  final bool host;
  final Map<String, int> teams;
  final List<TeamInfo> info;
  final int players;
  final edits = <(int, String?, String?)>[];
  final starts = <String>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(
        id: 'r1',
        code: '123456',
        settings: RoomSettings(
          maxPlayers: 8,
          nextQuizId: 'q1',
          nextModeId: _teams.id,
          nextItemSeconds: 30,
        ),
        visibility: 'PRIVATE',
      ),
      players: [
        for (var i = 1; i <= players; i++)
          RoomPlayer(
            userId: 'u$i',
            name: _names[i - 1],
            role: i == (host ? 1 : 2) ? 'HOST' : 'PLAYER',
          ),
      ],
      teams: teams,
      teamInfo: info,
      me: {'role': host ? 'HOST' : 'PLAYER'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async => null;

  @override
  Future<AckErr<Map<String, dynamic>>?> editTeam(
    int team, {
    String? name,
    String? captainId,
  }) async {
    edits.add((team, name, captainId));
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> start({
    required String quizId,
    required String modeRef,
    String? kind,
    String? difficulty,
  }) async {
    starts.add(modeRef);
    return null;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

void main() {
  Future<void> lobby(WidgetTester tester, _Room room, {Locale locale = en}) => pumpScreen(
    tester,
    const RoomLobbyScreen(roomId: 'r1'),
    locale: locale,
    overrides: [
      roomControllerProvider('r1').overrideWith(() => room),
      callControllerProvider('r1').overrideWith(_Call.new),
      entitlementsProvider.overrideWith((ref) async => const Entitlements()),
      flagProvider(FlagKeys.teamPlay).overrideWithValue(true),
      quizDetailProvider('q1').overrideWith(
        (ref) async => QuizDetail(
          card: const QuizCard(
            id: 'q1',
            title: 'Capitals of the world',
            format: QuizFormat.classic,
            itemCount: 20,
          ),
          modes: [officialMode('classic')],
        ),
      ),
      modeByRefProvider(_teams.id).overrideWith((ref) async => _teams),
      teamsModeProvider.overrideWith((ref) async => _teams),
      modesProvider(format: 'CLASSIC').overrideWith((ref) async => [officialMode('classic')]),
    ],
  );

  Finder inSides(Finder what) => find.descendant(of: find.byType(TeamSides), matching: what);

  LammaButton play(WidgetTester tester) =>
      tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Play'));

  testWidgets('shows the two sides with their names and captains, and starts', (tester) async {
    final room = _Room();
    await lobby(tester, room);
    expect(inSides(find.text('Red team')), findsOneWidget);
    expect(inSides(find.text('Sharks')), findsOneWidget);
    expect(inSides(find.bySemanticsLabel(RegExp('Mona Adel, Captain'))), findsOneWidget);
    expect(inSides(find.bySemanticsLabel(RegExp('Sara, Captain'))), findsOneWidget);
    expect(inSides(find.textContaining('The star is the captain')), findsOneWidget);
    // Ali has no side yet, which does not hold the game: the server deals him one.
    await tester.tap(find.widgetWithText(LammaButton, 'Play'));
    await settle(tester);
    expect(room.starts, [_teams.id]);
    expectNoEmojiText(tester);
  });

  testWidgets('a side with nobody on it, and nobody to deal to it, holds the start', (
    tester,
  ) async {
    await lobby(tester, _Room(players: 2, teams: const {'u1': 0, 'u2': 0}));
    expect(play(tester).onPressed, isNull);
    expect(find.text('Each team needs at least one player'), findsOneWidget);
  });

  testWidgets('the captain hands the star on and names the side', (tester) async {
    // Omar hosts; Mona is the red captain.
    final room = _Room(host: false);
    await lobby(tester, room);
    await pick(tester, inSides(find.text('Omar')));
    await tester.tap(find.text('Make Omar the captain'));
    await settle(tester);
    expect(room.edits, [(0, null, 'u2')]);

    await pick(tester, inSides(find.text('Red team')));
    await tester.enterText(find.byType(TextField).last, 'Eagles');
    await settle(tester);
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(room.edits.last, (0, 'Eagles', null));
  });

  testWidgets('a player who is no captain changes nobody', (tester) async {
    final room = _Room(
      host: false,
      info: const [
        TeamInfo(team: 0, captainId: 'u2'),
        TeamInfo(team: 1, captainId: 'u3'),
      ],
    );
    await lobby(tester, room);
    await pick(tester, inSides(find.text('Omar')));
    expect(find.textContaining('Make Omar'), findsNothing);
    await pick(tester, inSides(find.text('Red team')));
    expect(find.text('Name the team'), findsNothing);
    expect(room.edits, isEmpty);
  });
}
