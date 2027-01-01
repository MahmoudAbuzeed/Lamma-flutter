import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/domain/team_play.dart';
import 'package:lamma/features/match/presentation/winner_show.dart';
import 'package:lamma/features/occasions/domain/occasion.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_dress.dart';
import 'package:lamma/shared/decor/avatar_frame.dart';
import 'package:lamma/shared/decor/table_top.dart';
import 'package:lamma/shared/decor/win_show.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _room = Room(id: 'r1', code: '123456');

const _state = RoomState(
  room: _room,
  table: 'table-gingham',
  players: [
    RoomPlayer(userId: 'u1', name: 'Mona', role: 'HOST', frame: 'frame-gold'),
    RoomPlayer(userId: 'u2', name: 'Omar', celebration: 'win-lanterns'),
    RoomPlayer(userId: 'u3', name: 'Sara', frame: 'frame-from-later'),
  ],
  spectators: [RoomPlayer(userId: 'u4', name: 'Ali', frame: 'frame-stars')],
);

class _Room extends RoomController {
  _Room(this.initial);

  final RoomState initial;

  @override
  RoomSession build(String roomId) => RoomSession(status: RoomStatus.joined, state: initial);

  void set(RoomState next) => state = state.copyWith(state: next);
}

class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;

  @override
  LiveMatchState build(String matchId) => initial;

  void show(LiveMatchState next) => state = next;
}

/// Counts how often it is made from nothing.
class _Kept extends StatefulWidget {
  const _Kept(this.made);

  final VoidCallback made;

  @override
  State<_Kept> createState() => _KeptState();
}

class _KeptState extends State<_Kept> {
  @override
  void initState() {
    super.initState();
    widget.made();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

List<Standing> _scores(Map<String, int> of) => [
  for (final e in of.entries) Standing(userId: e.key, name: e.key, score: e.value),
];

LiveMatchState _at(MatchPhase phase, {Map<String, int> scores = const {}}) => LiveMatchState(
  phase: PhaseInfo(phase: phase.wire),
  standings: _scores(scores),
);

void main() {
  test('a room is dressed by what its people have on, whoever watches included', () {
    final dress = dressOf(_state);
    expect(dress.frames, {'u1': AvatarFrame.gold, 'u4': AvatarFrame.stars});
    expect(dress.wins, {'u2': WinDecor.lanterns});
    expect(dress.table, TableDecor.gingham);
    expect(dress, dressOf(_state), reason: 'an equal room rebuilds nothing');
    expect(dressOf(null).frames, isEmpty);
  });

  test('the snapshot and a change of settings say whose day the room is for', () async {
    final socket = FakeGameSocket();
    addTearDown(socket.closeEvents);
    final container = ProviderContainer(
      overrides: [
        gameSocketProvider.overrideWithValue(socket),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
      ],
    )..listen(roomControllerProvider('r1'), (_, _) {});
    addTearDown(container.dispose);
    RoomState? read() => container.read(roomControllerProvider('r1')).state;
    socket.acks['room:join'] = (_) => const AckOk({
      'ok': true,
      'snapshot': {
        'room': {'id': 'r1', 'code': '123456', 'settings': <String, dynamic>{}},
        'players': [
          {'userId': 'u1', 'name': 'Mona', 'frame': 'frame-beads', 'celebration': 'win-petals'},
        ],
        'table': 'table-copper',
        'occasion': {'quizId': 'q1', 'occasion': 'wedding', 'name': 'Sara', 'photoUrl': null},
      },
      'match': null,
    });
    await container.read(roomControllerProvider('r1').notifier).join();
    expect(read()?.occasion?.occasion, OccasionKind.wedding);
    expect(read()?.occasion?.name, 'Sara');
    expect(dressOf(read()).table, TableDecor.copper);
    expect(dressOf(read()).frames, {'u1': AvatarFrame.beads});

    socket.push('room:settings_changed', {
      'roomId': 'r1',
      'settings': {'nextModeId': 'classic'},
    });
    await flush();
    expect(read()?.occasion, isNotNull, reason: 'an older server says nothing about it');

    socket.push('room:settings_changed', {
      'roomId': 'r1',
      'settings': {'nextModeId': 'classic'},
      'occasion': null,
    });
    await flush();
    expect(read()?.occasion, isNull);
  });

  testWidgets("a face wears its player's frame, and the host's table lies under the screen", (
    tester,
  ) async {
    final room = _Room(_state);
    var made = 0;
    await pumpScreen(
      tester,
      RoomDressScope(
        roomId: 'r1',
        child: LammaScaffold(
          body: Column(
            children: [
              const UserAvatar(name: 'Mona', userId: 'u1'),
              const UserAvatar(name: 'Omar', userId: 'u2'),
              Expanded(child: _Kept(() => made++)),
            ],
          ),
        ),
      ),
      overrides: [roomControllerProvider('r1').overrideWith(() => room)],
    );
    List<AvatarFrame?> worn() => [
      for (final f in tester.widgetList<FramedAvatar>(find.byType(FramedAvatar))) f.frame,
    ];
    Finder cloth(TableDecor decor) => find.byWidgetPredicate(
      (w) =>
          w is CustomPaint &&
          w.painter is TablePainter &&
          (w.painter! as TablePainter).decor == decor,
    );
    expect(worn(), [AvatarFrame.gold, null]);
    expect(cloth(TableDecor.gingham), findsOneWidget);

    room.set(_state.copyWith(table: null));
    await settle(tester);
    expect(cloth(TableDecor.gingham), findsNothing);
    room.set(_state.copyWith(table: 'table-khayamiya'));
    await settle(tester);
    expect(cloth(TableDecor.khayamiya), findsOneWidget);
    expect(made, 1, reason: 'a new cloth does not build the screen on it again');
  });

  group('who won', () {
    test('everyone level on the best score, and nobody without one', () {
      expect(winnersOf(_at(MatchPhase.podium, scores: {'u1': 30, 'u2': 50, 'u3': 50})), [
        'u2',
        'u3',
      ]);
      expect(winnersOf(_at(MatchPhase.podium, scores: {'u1': 0, 'u2': 0})), isEmpty);
      expect(winnersOf(const LiveMatchState()), isEmpty);
    });

    test('in a game of two sides, the side that won it and nobody for a draw', () {
      LiveMatchState game(int a, int b) => LiveMatchState(
        standings: const [
          Standing(userId: 'u1', score: 90, team: 0),
          Standing(userId: 'u2', score: 10, team: 1),
          Standing(userId: 'u3', score: 5),
        ],
        teamPlay: TeamPlay(
          rows: [
            TeamRow(team: 0, score: a, rank: a >= b ? 1 : 2),
            TeamRow(team: 1, score: b, rank: b >= a ? 1 : 2),
          ],
        ),
      );
      expect(winnersOf(game(3, 7), teams: const {'u3': 1}), ['u2', 'u3']);
      expect(winnersOf(game(4, 4)), isEmpty);
    });
  });

  group("the winner's celebration", () {
    Future<_Match> watch(
      WidgetTester tester, {
      required MatchPhase from,
      RoomState room = _state,
      MotionScale motion = MotionScale.full,
    }) async {
      final match = _Match(_at(from));
      await pumpScreen(
        tester,
        const WinnerShow(matchId: 'm1', roomId: 'r1', child: SizedBox()),
        motion: motion,
        overrides: [
          roomControllerProvider('r1').overrideWith(() => _Room(room)),
          matchControllerProvider('m1').overrideWith(() => match),
        ],
      );
      return match;
    }

    WinDecor? playing(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((p) => p.painter)
        .whereType<WinPainter>()
        .firstOrNull
        ?.decor;

    testWidgets('plays once over the screen as the game ends, then is gone', (tester) async {
      final match = await watch(tester, from: MatchPhase.leaderboard);
      match.show(_at(MatchPhase.podium, scores: {'u1': 10, 'u2': 40}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), WinDecor.lanterns);
      await tester.pump(WinShow.length);
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), isNull);
    });

    testWidgets('a winner with none has none', (tester) async {
      final match = await watch(tester, from: MatchPhase.leaderboard);
      match.show(_at(MatchPhase.podium, scores: {'u1': 50, 'u2': 40}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), isNull);
    });

    testWidgets("a room for somebody's day lets balloons go whoever won", (tester) async {
      final match = await watch(
        tester,
        from: MatchPhase.leaderboard,
        room: _state.copyWith(
          occasion: const Occasion(quizId: 'q1', name: 'Sara'),
        ),
      );
      match.show(_at(MatchPhase.podium, scores: {'u1': 50, 'u2': 40}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), WinDecor.balloons);
      await tester.pump(WinShow.length);
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('a phone that comes back to a game already over sees no show', (tester) async {
      final match = await watch(tester, from: MatchPhase.starting);
      match.show(_at(MatchPhase.podium, scores: {'u2': 40}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), isNull);
    });

    testWidgets('nothing flies under reduced motion', (tester) async {
      final match = await watch(tester, from: MatchPhase.leaderboard, motion: MotionScale.off);
      match.show(_at(MatchPhase.podium, scores: {'u2': 40}));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(playing(tester), isNull);
    });
  });
}
