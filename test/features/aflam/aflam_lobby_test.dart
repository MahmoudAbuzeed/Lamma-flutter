import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/aflam/presentation/aflam_lobby_panel.dart';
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
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

const _aflam = RoomSettings(maxPlayers: 8, videoEnabled: true, nextModeId: 'aflam');
const _quiz = RoomSettings(
  maxPlayers: 8,
  videoEnabled: true,
  nextQuizId: 'q1',
  nextModeId: 'classic',
);
const _names = ['Mona Adel', 'Omar', 'Sara', 'Ali', 'Nour'];

/// A room the test owns: u1 (the player under test) and [players] - 1 others.
class _Room extends RoomController {
  _Room({
    required this.settings,
    this.host = true,
    this.players = 4,
    this.teams = const {'u1': 0, 'u3': 1},
    this.public = false,
  });

  final RoomSettings settings;
  final bool host;
  final int players;
  final Map<String, int> teams;
  final bool public;
  final patches = <Map<String, dynamic>>[];
  final moves = <(int?, String?)>[];
  final aflamStarts = <(int?, int?, String?)>[];
  int shuffles = 0;
  int quizStarts = 0;

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(
        id: 'r1',
        code: 'ABCD12',
        settings: settings,
        visibility: public ? 'PUBLIC' : 'PRIVATE',
      ),
      players: [
        for (var i = 1; i <= players; i++)
          RoomPlayer(
            userId: 'u$i',
            name: _names[i - 1],
            role: (i == 1) == host && (i == 1 || i == 2) ? 'HOST' : 'PLAYER',
          ),
      ],
      teams: teams,
      me: {'role': host ? 'HOST' : 'PLAYER'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  void matchStarts(String id) => state = state.copyWith(matchId: id);

  @override
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async {
    patches.add(patch);
    final s = state.state!;
    final saved = RoomSettings.fromJson({...s.room.settings.toJson(), ...patch});
    state = state.copyWith(
      state: s.copyWith(room: s.room.copyWith(settings: saved)),
    );
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> setTeam(int? team, {String? userId}) async {
    moves.add((team, userId));
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> shuffleTeams() async {
    shuffles++;
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> startAflam({
    int? targetScore,
    int? actSeconds,
    String? difficulty,
  }) async {
    aflamStarts.add((targetScore, actSeconds, difficulty));
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> start({
    required String quizId,
    required String modeRef,
    String? kind,
    String? difficulty,
  }) async {
    quizStarts++;
    return null;
  }
}

class _Call extends CallController {
  _Call([this.initial = const CallState()]);

  final CallState initial;
  int cameras = 0;

  @override
  CallState build(String roomId) => initial;

  @override
  Future<void> ensureCamera() async => cameras++;
}

Widget _stressed(Widget screen) => Builder(
  builder: (context) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
    child: Align(
      alignment: Alignment.topCenter,
      child: SizedBox(width: 360, child: screen),
    ),
  ),
);

const _classic = Mode(id: 'classic', slug: 'classic', name: 'Classic');

void main() {
  Future<(_Room, _Call, NavLog)> lobby(
    WidgetTester tester,
    _Room room, {
    bool aflamOn = true,
    Locale locale = en,
    bool stressed = false,
    _Call? call,
  }) async {
    const screen = RoomLobbyScreen(roomId: 'r1');
    final theCall = call ?? _Call();
    final nav = await pumpScreen(
      tester,
      stressed ? _stressed(screen) : screen,
      locale: locale,
      overrides: [
        roomControllerProvider('r1').overrideWith(() => room),
        callControllerProvider('r1').overrideWith(() => theCall),
        entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        flagProvider(FlagKeys.aflam).overrideWithValue(aflamOn),
        quizDetailProvider('q1').overrideWith(
          (ref) async => const QuizDetail(
            card: QuizCard(
              id: 'q1',
              title: 'Capitals of the world',
              format: QuizFormat.classic,
              itemCount: 20,
            ),
          ),
        ),
        modeByRefProvider('classic').overrideWith((ref) async => _classic),
        modesProvider(format: 'CLASSIC').overrideWith((ref) async => const [_classic]),
      ],
    );
    return (room, theCall, nav);
  }

  Finder inPanel(Finder what) => find.descendant(of: find.byType(AflamLobbyPanel), matching: what);

  testWidgets('the host finds Aflam beside the quiz modes and switches the room to it', (
    tester,
  ) async {
    final (room, _, _) = await lobby(tester, _Room(settings: _quiz));
    expect(find.byType(AflamLobbyPanel), findsNothing);
    await scrollTo(tester, find.byType(AflamModeChip));
    // First in the rail: `GET /modes?format=` never lists a mode with no quiz.
    expect(
      tester.getTopLeft(find.byType(AflamModeChip)).dx,
      lessThan(tester.getTopLeft(find.text('Classic')).dx),
    );

    await tester.tap(find.byType(AflamModeChip));
    await settle(tester);

    expect(room.patches.single, {'nextModeId': 'aflam'});
    expect(find.byType(AflamLobbyHeader), findsOneWidget);
    expect(find.byType(AflamLobbyPanel), findsOneWidget);
    expect(find.text('Capitals of the world'), findsNothing);
    expectNoEmojiText(tester);
  });

  testWidgets('with no quiz picked the host has a button for it', (tester) async {
    final (room, _, _) = await lobby(tester, _Room(settings: const RoomSettings(maxPlayers: 8)));
    await tester.tap(find.text('Play Aflam'));
    await settle(tester);
    expect(room.patches.single, {'nextModeId': 'aflam'});
  });

  testWidgets('where Aflam is off nothing offers it', (tester) async {
    await lobby(tester, _Room(settings: _quiz), aflamOn: false);
    expect(find.byType(AflamModeChip), findsNothing);
    expect(find.text('Play Aflam'), findsNothing);
  });

  testWidgets('a player who is not the host is offered nothing either', (tester) async {
    await lobby(tester, _Room(settings: _quiz, host: false));
    expect(find.byType(AflamModeChip), findsNothing);
  });

  testWidgets('the two sides, who has none, and the ways onto them', (tester) async {
    final (room, _, _) = await lobby(tester, _Room(settings: _aflam));
    await scrollTo(tester, find.text('The two teams'));
    expect(inPanel(find.text('Red team')), findsOneWidget);
    expect(inPanel(find.text('Blue team')), findsOneWidget);
    expect(inPanel(find.text('No team yet')), findsOneWidget);
    // Mona is on red and Sara on blue; Omar and Ali wait.
    final red = tester.getTopLeft(inPanel(find.text('Red team')));
    expect(tester.getTopLeft(inPanel(find.text('Mona Adel'))).dy, greaterThan(red.dy));
    expect(
      tester.getTopLeft(inPanel(find.text('Omar'))).dy,
      greaterThan(tester.getTopLeft(inPanel(find.text('No team yet'))).dy),
    );

    // My own side offers the way off it, the other one the way onto it.
    await tester.tap(inPanel(find.text('Join')));
    await tester.tap(inPanel(find.text('Leave the team')));
    await tester.pump();
    expect(room.moves, [(1, null), (null, null)]);

    await tester.tap(inPanel(find.text('Shuffle')));
    await tester.pump();
    expect(room.shuffles, 1);

    // The host moves anyone.
    await tester.tap(inPanel(find.text('Omar')));
    await settle(tester);
    expect(find.text('Move Omar to'), findsOneWidget);
    await tester.tap(find.text('Blue team').last);
    await settle(tester);
    expect(room.moves.last, (1, 'u2'));
    expectNoEmojiText(tester);
  });

  testWidgets('the host sets the target and the stage time', (tester) async {
    final (room, _, _) = await lobby(tester, _Room(settings: _aflam));
    await scrollTo(tester, find.text('Time on stage'));
    await tester.tap(inPanel(find.text('5')));
    await settle(tester);
    await tester.tap(inPanel(find.text('90s')));
    await settle(tester);
    expect(room.patches, [
      {'nextTargetScore': 5},
      {'nextActSeconds': 90},
    ]);
    expect(inPanel(find.byType(DifficultyPicker)), findsOneWidget);
  });

  testWidgets('a player reads what the host chose and has no host controls', (tester) async {
    await lobby(
      tester,
      _Room(settings: _aflam.copyWith(nextTargetScore: 5, nextActSeconds: 90), host: false),
    );
    await scrollTo(tester, find.text('First to 5 · 90 s a turn'));
    expect(find.text('Shuffle'), findsNothing);
    expect(find.text('Start Aflam'), findsNothing);
    expect(find.text('Play a quiz instead'), findsNothing);
    expect(find.text('Waiting for the host to start'), findsOneWidget);
    // A player still picks a side.
    expect(inPanel(find.text('Join')), findsOneWidget);
  });

  testWidgets('everyone is asked onto camera before the game', (tester) async {
    final (_, call, _) = await lobby(tester, _Room(settings: _aflam));
    await scrollTo(tester, find.text('Join with camera'));
    await tester.tap(find.text('Join with camera'));
    await tester.pump();
    expect(call.cameras, 1);
  });

  testWidgets('a camera that is on says so', (tester) async {
    await lobby(
      tester,
      _Room(settings: _aflam),
      call: _Call(
        const CallState(
          status: CallStatus.connected,
          camOn: true,
          videoAllowed: true,
          canPublish: true,
        ),
      ),
    );
    await scrollTo(tester, find.text('Your camera is on'));
    expect(find.text('Join with camera'), findsNothing);
    expect(find.text('Turn on camera'), findsNothing);
  });

  testWidgets('four players and video start a game with no quiz', (tester) async {
    final (room, _, _) = await lobby(
      tester,
      _Room(settings: _aflam.copyWith(nextTargetScore: 5, nextDifficulty: 'EASY')),
    );
    await tester.tap(find.text('Start Aflam'));
    await settle(tester);
    expect(room.aflamStarts, [(5, null, 'EASY')]);
    expect(room.quizStarts, 0);
  });

  testWidgets('three players cannot start, and the button says what is missing', (tester) async {
    final (room, _, _) = await lobby(tester, _Room(settings: _aflam, players: 3));
    expect(find.text('You need 4 players here, two on each team'), findsOneWidget);
    await tester.tap(find.text('Start Aflam'));
    await settle(tester);
    expect(room.aflamStarts, isEmpty);
  });

  testWidgets('a room with no video is told so, and the host turns it on', (tester) async {
    final (room, _, _) = await lobby(tester, _Room(settings: _aflam.copyWith(videoEnabled: false)));
    expect(find.text('Aflam is played on camera. Turn on video for this room.'), findsWidgets);
    await tester.tap(find.text('Start Aflam'));
    await settle(tester);
    expect(room.aflamStarts, isEmpty);

    await scrollTo(tester, find.text('Turn on video'));
    await tester.tap(find.text('Turn on video'));
    await settle(tester);
    expect(room.patches.single, {'videoEnabled': true});
    expect(find.text('Turn on video'), findsNothing);
  });

  testWidgets('a public room can have no video, so it is not offered there', (tester) async {
    await lobby(tester, _Room(settings: _aflam.copyWith(videoEnabled: false), public: true));
    await scrollTo(tester, find.textContaining('A public room'));
    expect(find.text('Turn on video'), findsNothing);
  });

  testWidgets('the game opens on the Aflam screens for everyone in the room', (tester) async {
    final (room, _, nav) = await lobby(tester, _Room(settings: _aflam, host: false));
    room.matchStarts('m1');
    await settle(tester);
    expect(nav.single, '/match/m1?room=r1&aflam=1');
  });

  testWidgets('the host goes back to a quiz from the header', (tester) async {
    final (_, _, nav) = await lobby(tester, _Room(settings: _aflam));
    await tester.tap(find.text('Play a quiz instead'));
    await settle(tester);
    expect(nav.single, contains('pick'));
  });

  for (final locale in [arEG, en]) {
    testWidgets('fits a narrow phone with large text ($locale)', (tester) async {
      await lobby(
        tester,
        _Room(settings: _aflam, players: 5, teams: const {'u1': 0, 'u2': 0, 'u3': 1, 'u4': 1}),
        locale: locale,
        stressed: true,
      );
      await scrollTo(tester, find.byType(DifficultyPicker));
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  }
}
