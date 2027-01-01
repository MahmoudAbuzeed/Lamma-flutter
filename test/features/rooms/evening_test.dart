import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/media/picture_cache.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/theme/lamma_icons.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/games/data/games_repository.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/features/games/presentation/game_steps.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/evening.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/evening_views.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/features/share/presentation/share_result.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Room extends RoomController {
  _Room({this.mode, this.night, this.host = true, this.alone = false});

  final String? mode;
  final Evening? night;
  final bool host;
  final bool alone;
  final asked = <String>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(
        id: 'r1',
        code: '123456',
        settings: RoomSettings(nextModeId: mode),
      ),
      players: [
        RoomPlayer(userId: 'u1', name: 'Mona', role: host ? 'HOST' : 'PLAYER'),
        if (!alone) RoomPlayer(userId: 'u2', name: 'Omar', role: host ? 'PLAYER' : 'HOST'),
      ],
      me: {'role': host ? 'HOST' : 'PLAYER'},
      evening: night,
    ),
  );

  void put(Evening? night) => state = state.copyWith(state: state.state!.copyWith(evening: night));

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<AckErr<Map<String, dynamic>>?> startBoard(String modeRef) async {
    asked.add('start $modeRef');
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> nextOfEvening() async {
    asked.add('next');
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> stopEvening() async {
    asked.add('stop');
    return null;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

class _NoPictures extends PictureCache {
  const _NoPictures();

  @override
  Future<void> warm(Iterable<String> links) async {}
}

Map<String, dynamic> _place(String id, int place, int points) => {
  'userId': id,
  'score': 10,
  'place': place,
  'points': points,
};

Map<String, dynamic> _row(String id, String name, int points, int place) => {
  'userId': id,
  'name': name,
  'avatarUrl': null,
  'points': points,
  'wins': 0,
  'place': place,
};

/// The night as the server sends it: one game played, the second next.
Evening _night([Map<String, dynamic> more = const {}]) => Evening.fromJson({
  'id': 'e1',
  'state': 'between',
  'idx': 1,
  'games': [
    {
      'key': 'quick-eye',
      'matchId': 'm1',
      'places': [_place('u2', 1, 5), _place('u1', 2, 3)],
    },
    {'key': 'memory-pairs', 'matchId': null, 'places': null},
    {'key': 'where-is-it', 'matchId': null, 'places': null},
    {'key': 'draw-and-guess', 'matchId': null, 'places': null},
  ],
  'table': [_row('u2', 'Omar', 5, 1), _row('u1', 'Mona', 3, 2)],
  'nextAt': DateTime.now().millisecondsSinceEpoch + 15000,
  'waiting': null,
  ...more,
});

Map<String, dynamic> get _over => {
  'state': 'done',
  'idx': 4,
  'nextAt': null,
  'games': [
    for (final (i, key) in const [
      'quick-eye',
      'memory-pairs',
      'where-is-it',
      'draw-and-guess',
    ].indexed)
      {
        'key': key,
        'matchId': 'm${i + 1}',
        'places': i == 2 ? const <dynamic>[] : [_place('u2', 1, 5), _place('u1', 2, 3)],
      },
  ],
  'table': [_row('u2', 'Omar', 15, 1), _row('u1', 'Mona', 9, 2)],
};

void main() {
  group('what the server says', () {
    test('the night, its next game and its winners', () {
      final n = _night();
      expect((n.awaitsNext, n.isOver), (true, false));
      expect(n.next?.game, GameKey.memoryPairs);
      expect(n.last?.game, GameKey.quickEye);
      expect((n.holds('m1'), n.holds('m2')), (true, false));
      final over = _night(_over);
      expect((over.isOver, over.next, over.winners.single.name), (true, null, 'Omar'));
    });

    test('level at the top is two winners, and no points is none', () {
      expect(
        _night({
          'table': [_row('u1', 'Mona', 8, 1), _row('u2', 'Omar', 8, 1)],
        }).winners,
        hasLength(2),
      );
      expect(
        _night({
          'table': [_row('u1', 'Mona', 0, 1)],
        }).winners,
        isEmpty,
      );
    });

    test('a state this build does not know reads as over, never as a game to wait for', () {
      expect(_night({'state': 'encore'}).isOver, isTrue);
    });
  });

  group('in the lobby', () {
    Future<_Room> lobby(WidgetTester tester, _Room room, {Locale locale = en}) async {
      await pumpScreen(
        tester,
        const RoomLobbyScreen(roomId: 'r1'),
        locale: locale,
        motion: MotionScale.off,
        overrides: [
          roomControllerProvider('r1').overrideWith(() => room),
          callControllerProvider('r1').overrideWith(_Call.new),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
          flagProvider(FlagKeys.reactions).overrideWithValue(true),
          gamesProvider.overrideWith((ref) async => const []),
        ],
      );
      return room;
    }

    for (final locale in [en, arEG]) {
      testWidgets('says what it is and how it goes, with nothing to pick ($locale)', (
        tester,
      ) async {
        await lobby(tester, _Room(mode: eveningModeRef), locale: locale);
        expect(find.byType(EveningLobbyHeader), findsOneWidget);
        expect(find.byType(EveningCard), findsNothing);
        await tester.scrollUntilVisible(find.byType(EveningSteps), 200);
        expect(tester.takeException(), isNull);
        expectNoEmojiText(tester);
      });
    }

    testWidgets('one tap starts it', (tester) async {
      final room = await lobby(tester, _Room(mode: eveningModeRef));
      await tester.tap(find.widgetWithText(LammaButton, 'Start the night'));
      await settle(tester);
      expect(room.asked, ['start evening']);
    });

    testWidgets('it needs somebody to play against', (tester) async {
      await lobby(tester, _Room(mode: eveningModeRef, alone: true));
      final start = find.widgetWithText(LammaButton, 'Start the night');
      expect(tester.widget<LammaButton>(start).onPressed, isNull);
    });

    testWidgets('between two games the host goes on with it, or ends it', (tester) async {
      final room = await lobby(tester, _Room(mode: eveningModeRef, night: _night()));
      expect(find.byType(EveningCard), findsOneWidget);
      expect(find.text('Game 2 of 4'), findsOneWidget);
      expect(find.text('Next: Memory pairs'), findsOneWidget);
      expect(find.text('+5'), findsOneWidget);
      await tester.tap(find.widgetWithText(LammaButton, 'Start it now'));
      await settle(tester);
      expect(room.asked, ['next']);

      // Ending it asks first.
      await tester.tap(find.widgetWithText(LammaButton, 'End the night here'));
      await settle(tester);
      await tester.tap(find.text('Cancel'));
      await settle(tester);
      expect(room.asked, ['next']);
      await tester.tap(find.widgetWithText(LammaButton, 'End the night here'));
      await settle(tester);
      await tester.tap(find.widgetWithText(TextButton, 'End the night here'));
      await settle(tester);
      expect(room.asked, ['next', 'stop']);
    });

    testWidgets('a guest of the room only waits', (tester) async {
      await lobby(
        tester,
        _Room(
          mode: eveningModeRef,
          host: false,
          night: _night({'state': 'waiting', 'nextAt': null, 'waiting': 'start_failed'}),
        ),
      );
      expect(find.text('The host will start the next game.'), findsOneWidget);
      expect(find.widgetWithText(LammaButton, 'Start it now'), findsNothing);
      expect(find.byType(SecondsLeft), findsNothing);
    });

    testWidgets('a night that is over stays while the room is for one', (tester) async {
      await lobby(tester, _Room(mode: eveningModeRef, night: _night(_over)));
      expect(find.text('The night is over'), findsOneWidget);
      expect(find.text('Skipped'), findsOneWidget);
    });

    testWidgets('and is off the page once the host picks another game', (tester) async {
      await lobby(tester, _Room(mode: 'quick-eye', night: _night(_over)));
      expect(find.byType(EveningCard), findsNothing);
    });
  });

  group('in its matches', () {
    late FakeGameSocket socket;
    setUp(() => socket = FakeGameSocket());
    tearDown(() => socket.closeEvents());

    Future<_Room> match(WidgetTester tester, _Room room, {Locale locale = en}) async {
      await pumpScreen(
        tester,
        const LiveMatchScreen(matchId: 'm1', roomId: 'r1'),
        socket: socket,
        locale: locale,
        overrides: [
          roomControllerProvider('r1').overrideWith(() => room),
          callControllerProvider('r1').overrideWith(_Call.new),
          pictureCacheProvider.overrideWithValue(const _NoPictures()),
          flagProvider(FlagKeys.reactions).overrideWithValue(true),
        ],
      );
      socket.push('match:started', {
        'matchId': 'm1',
        'quiz': null,
        'mode': {'id': 'quick-eye', 'slug': 'quick-eye', 'name': 'quick-eye'},
        'itemCount': 0,
        'itemTimeMs': 30000,
        'rules': {
          'board': {'game': 'quick-eye', 'target': 5, 'playSeconds': 30, 'resultSeconds': 2},
        },
        'players': [
          {'userId': 'u1', 'name': 'Mona'},
          {'userId': 'u2', 'name': 'Omar'},
        ],
      });
      await settle(tester);
      return room;
    }

    void podium() => socket
      ..push('match:podium', {
        'matchId': 'm1',
        'seq': 1,
        'standings': [
          {'userId': 'u2', 'name': 'Omar', 'score': 5, 'rank': 1},
          {'userId': 'u1', 'name': 'Mona', 'score': 2, 'rank': 2},
        ],
        'xp': {'u1': 13, 'u2': 40},
      })
      ..push('match:phase', {
        'matchId': 'm1',
        'seq': 2,
        'phase': 'PODIUM',
        'phaseSeq': 9,
        'itemIdx': -1,
        'endsAt': DateTime.now().millisecondsSinceEpoch + 20000,
      });

    testWidgets('nobody chose this game, so its countdown says how it is played', (tester) async {
      final playing = _night({'state': 'playing', 'idx': 0, 'table': const <dynamic>[]});
      await match(tester, _Room(night: playing));
      expect(tester.widget<GameSteps>(find.byType(GameSteps)).game, GameKey.quickEye);
      expect(tester.takeException(), isNull);
    });

    testWidgets('its end shows the night’s table and what is next, with no rematch', (
      tester,
    ) async {
      final room = await match(tester, _Room(night: _night()));
      podium();
      await settle(tester);
      expect(find.byType(EveningCard), findsOneWidget);
      expect(find.text('Next: Memory pairs'), findsOneWidget);
      expect(find.text('Play again'), findsNothing);
      await tester.tap(find.widgetWithText(LammaButton, 'Start it now'));
      await settle(tester);
      expect(room.asked, ['next']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the last one crowns the winner of the night, to share or play again', (
      tester,
    ) async {
      final room = await match(tester, _Room(night: _night()), locale: arEG);
      podium();
      await settle(tester);
      room.put(_night(_over));
      await settle(tester);
      expect(find.byType(ShareResultButton), findsOneWidget);
      expect(find.byType(SecondsLeft), findsNothing);
      await tester.tap(find.byIcon(LammaIcons.replay));
      await settle(tester);
      expect(room.asked, ['start evening']);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  });
}
