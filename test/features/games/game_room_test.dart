import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/games/data/games_repository.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/features/games/presentation/game_steps.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

class _Room extends RoomController {
  _Room(this.settings, {this.alone = false, this.host = true});

  final RoomSettings settings;
  final bool alone;
  final bool host;
  final patches = <Map<String, dynamic>>[];
  final started = <String>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(id: 'r1', code: '123456', settings: settings),
      players: [
        RoomPlayer(userId: 'u1', name: 'Mona', role: host ? 'HOST' : 'PLAYER'),
        if (!alone) RoomPlayer(userId: 'u2', name: 'Omar', role: host ? 'PLAYER' : 'HOST'),
      ],
      me: {'role': host ? 'HOST' : 'PLAYER'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async {
    patches.add(patch);
    return null;
  }

  @override
  Future<AckErr<Map<String, dynamic>>?> startBoard(String modeRef) async {
    started.add(modeRef);
    return null;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

void main() {
  Future<_Room> lobby(
    WidgetTester tester,
    RoomSettings settings, {
    Locale locale = en,
    bool reactions = true,
    bool alone = false,
    bool host = true,
    List<GameEntry> shelf = const [],
  }) async {
    final room = _Room(settings, alone: alone, host: host);
    await pumpScreen(
      tester,
      const RoomLobbyScreen(roomId: 'r1'),
      locale: locale,
      motion: MotionScale.off,
      overrides: [
        roomControllerProvider('r1').overrideWith(() => room),
        callControllerProvider('r1').overrideWith(_Call.new),
        entitlementsProvider.overrideWith(
          (ref) async => const Entitlements(capabilities: {Capability.premiumPacks: true}),
        ),
        flagProvider(FlagKeys.reactions).overrideWithValue(reactions),
        gamesProvider.overrideWith((ref) async => shelf),
      ],
    );
    return room;
  }

  for (final game in GameKey.values) {
    for (final locale in [en, arEG]) {
      testWidgets('a room made for ${game.wire} says what it is and how to play it ($locale)', (
        tester,
      ) async {
        await lobby(
          tester,
          RoomSettings(nextQuizId: game.board == null ? game.wire : null, nextModeId: game.wire),
          locale: locale,
        );
        expect(tester.widget<GameLobbyHeader>(find.byType(GameLobbyHeader)).game, game);
        await tester.scrollUntilVisible(find.byType(GameSteps), 200);
        expect(tester.widget<GameSteps>(find.byType(GameSteps)).room, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a game on a board asks the host only how long it goes on', (tester) async {
    final room = await lobby(tester, const RoomSettings(nextModeId: 'quick-eye'));
    expect(find.text('First to 10 points wins'), findsOneWidget);
    await tester.tap(find.text('Long'));
    await settle(tester);
    expect(room.patches, [
      {'nextBoardLength': 'LONG'},
    ]);
    await tester.tap(find.widgetWithText(LammaButton, 'Play'));
    await settle(tester);
    expect(room.started, ['quick-eye']);
  });

  const withSets = [
    GameEntry(
      key: 'draw-and-guess',
      mode: GameMode(id: 'm1', slug: 'draw-and-guess'),
      sets: [GameSet(key: 'masri', name: 'Masri', solo: false)],
    ),
  ];

  testWidgets("the host picks the words of the room's game, and goes back to its own", (
    tester,
  ) async {
    final room = await lobby(
      tester,
      const RoomSettings(nextModeId: 'draw-and-guess', nextGameSet: 'masri'),
      shelf: withSets,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('set-own')));
    await tester.tap(find.byKey(const ValueKey('set-own')));
    await settle(tester);
    expect(room.patches, [
      {'nextGameSet': null},
    ]);
  });

  testWidgets('a guest of the room reads which set it is, with nothing to pick', (tester) async {
    await lobby(
      tester,
      const RoomSettings(nextModeId: 'draw-and-guess', nextGameSet: 'masri'),
      shelf: withSets,
      host: false,
    );
    await tester.scrollUntilVisible(find.text('Masri'), 200);
    expect(find.byKey(const ValueKey('set-own')), findsNothing);
    expect(find.byKey(const ValueKey('set-masri')), findsNothing);
  });

  testWidgets('a game on a board needs somebody to play against', (tester) async {
    final room = await lobby(tester, const RoomSettings(nextModeId: 'quick-eye'), alone: true);
    final start = find.widgetWithText(LammaButton, 'Play');
    expect(tester.widget<LammaButton>(start).onPressed, isNull);
    expect(room.started, isEmpty);
  });

  testWidgets('a room with a quiz in it shows no game', (tester) async {
    await lobby(tester, const RoomSettings(nextModeId: 'classic'));
    expect(find.byType(GameLobbyHeader), findsNothing);
    expect(find.byType(GameSteps), findsNothing);
  });

  testWidgets('the host can stop the throwing for the whole room', (tester) async {
    final room = await lobby(tester, const RoomSettings(nextModeId: 'classic'));
    await tester.tap(find.byTooltip('Room settings'));
    await settle(tester);
    final row = find.widgetWithText(LammaSwitchRow, 'Throwing tomatoes and hearts');
    await tester.ensureVisible(row);
    expect(tester.widget<LammaSwitchRow>(row).value, isTrue);
    await tester.tap(find.descendant(of: row, matching: find.byType(Switch)));
    await settle(tester);
    await tester.ensureVisible(find.text('Save'));
    await tester.tap(find.text('Save'));
    await settle(tester);
    expect(room.patches.single, containsPair('reactions', false));
  });

  testWidgets('no such setting while throwing is switched off everywhere', (tester) async {
    await lobby(tester, const RoomSettings(nextModeId: 'classic'), reactions: false);
    await tester.tap(find.byTooltip('Room settings'));
    await settle(tester);
    expect(find.text('Throwing tomatoes and hearts'), findsNothing);
  });
}
