import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/features/quiz/presentation/quiz_detail_screen.dart' show ModeChip;
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/party_options.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/pump_screen.dart';

const _table = RoomSettings(
  maxPlayers: 8,
  nextQuizId: 'q1',
  nextModeId: 'party',
  nextPartyFlow: 'table',
  nextHostPlays: true,
  nextItemCount: 10,
  nextItemSeconds: 30,
);

class _Room extends RoomController {
  _Room({
    required this.settings,
    this.host = true,
    this.players = 2,
    this.matchId,
    this.rematchAt,
    this.startError,
  });

  final RoomSettings settings;

  /// What the server answers a start with, when it refuses it.
  final AckErr<Map<String, dynamic>>? startError;
  final bool host;
  final int players;
  final String? matchId;
  final DateTime? rematchAt;
  final patches = <Map<String, dynamic>>[];
  final starts = <(String, String)>[];

  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    matchId: matchId,
    rematchAt: rematchAt,
    state: RoomState(
      room: Room(id: 'r1', code: 'ABCD12', settings: settings),
      players: [
        RoomPlayer(userId: 'u1', name: 'Mona Adel', role: host ? 'HOST' : 'PLAYER'),
        for (var i = 2; i <= players; i++)
          RoomPlayer(
            userId: 'u$i',
            name: i == 2 ? 'Omar' : 'Player number $i with a long name',
            role: !host && i == 2 ? 'HOST' : 'PLAYER',
            connected: i.isEven,
          ),
      ],
      me: {'role': host ? 'HOST' : 'PLAYER'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  /// The server's `match:pending`: a game starts in the room.
  void matchStarts(String id) => state = state.copyWith(matchId: id);

  /// Saved as the server would, so a start after a patch plays the patch.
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
  Future<AckErr<Map<String, dynamic>>?> start({
    required String quizId,
    required String modeRef,
    String? kind,
    String? difficulty,
  }) async {
    starts.add((quizId, modeRef));
    return startError;
  }
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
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

const _party = Mode(
  id: 'party',
  slug: 'party',
  name: 'Party',
  rules: {
    'timer': {'kind': 'perItem', 'seconds': 30},
    'party': {'enabled': true},
  },
);
const _classic = Mode(id: 'classic', slug: 'classic', name: 'Classic');
const _speed = Mode(
  id: 'speed-run',
  slug: 'speed-run',
  name: 'Speed',
  rules: {
    'timer': {'kind': 'perItem', 'seconds': 5},
  },
);

const _otherPack = QuizCard(
  id: 'q2',
  title: 'Cairo street food',
  format: QuizFormat.classic,
  itemCount: 6,
);

/// Pops the stub page on top, as the match screen or the picker would.
void _popTop(WidgetTester tester, Object? result) =>
    GoRouter.of(tester.element(find.textContaining('stub:').last)).pop(result);

void main() {
  Future<(_Room, NavLog)> lobby(
    WidgetTester tester,
    _Room room, {
    int quizItems = 20,
    Locale locale = en,
    bool stressed = false,
  }) async {
    const screen = RoomLobbyScreen(roomId: 'r1');
    final nav = await pumpScreen(
      tester,
      stressed ? _stressed(screen) : screen,
      locale: locale,
      overrides: [
        roomControllerProvider('r1').overrideWith(() => room),
        callControllerProvider('r1').overrideWith(_Call.new),
        entitlementsProvider.overrideWith((ref) async => const Entitlements()),
        quizDetailProvider('q2').overrideWith((ref) async => const QuizDetail(card: _otherPack)),
        quizDetailProvider('q1').overrideWith(
          (ref) async => QuizDetail(
            card: QuizCard(
              id: 'q1',
              title: 'Egyptian films from a single frame',
              format: QuizFormat.classic,
              itemCount: quizItems,
            ),
          ),
        ),
        modeByRefProvider('party').overrideWith((ref) async => _party),
        modeByRefProvider('classic').overrideWith((ref) async => _classic),
        modeByRefProvider('speed-run').overrideWith((ref) async => _speed),
        modesProvider(format: 'CLASSIC')
            .overrideWith((ref) async => const [_classic, _party, _speed]),
        modesProvider(format: 'MULTIPLE_CHOICE')
            .overrideWith((ref) async => const [_classic, _party]),
      ],
    );
    return (room, nav);
  }

  testWidgets('the quiz comes first, then the code, then who is here', (tester) async {
    await lobby(tester, _Room(settings: _table));
    final quiz = tester.getTopLeft(find.text('Egyptian films from a single frame')).dy;
    final code = tester.getTopLeft(find.text('ABCD12')).dy;
    final players = tester.getTopLeft(find.text('Waiting for players…')).dy;
    expect(quiz, lessThan(code));
    expect(code, lessThan(players));
    expect(find.text('2 / 8'), findsOneWidget);
    expect(find.text('Mona Adel'), findsOneWidget);
    expect(find.text('Omar'), findsOneWidget);
    // The quiz's cover is a small pane of its own; the code is the one large one.
    expect(tester.widgetList<GlassPane>(find.byType(GlassPane)).where((p) => p.hero), hasLength(1));
    expectNoEmojiText(tester);
  });

  testWidgets('the code card offers WhatsApp with a sticker beside plain WhatsApp', (tester) async {
    await lobby(tester, _Room(settings: _table), stressed: true);
    expect(tester.takeException(), isNull);
    expect(find.text('WhatsApp'), findsOneWidget);
    await pick(tester, find.text('WhatsApp + sticker'));
    expect(find.text('Invite with a sticker'), findsOneWidget);
  });

  testWidgets('the host reads the game in a line under the quiz, and a tap opens its choices', (
    tester,
  ) async {
    final (room, _) = await lobby(tester, _Room(settings: _table));
    // A new lobby is about the code: the choices made on the way in stay folded.
    expect(find.text('10 questions'), findsOneWidget);
    expect(find.text('30s'), findsOneWidget);
    expect(find.byType(PartySegments<int?>), findsNothing);
    // A party's timer is the host's own number, so there is no level to pick.
    expect(find.byType(DifficultyPicker), findsNothing);

    await tester.tap(find.text('10 questions'));
    await settle(tester);
    final quiz = tester.getTopLeft(find.text('Egyptian films from a single frame')).dy;
    final count = tester.getTopLeft(find.byType(ItemCountOption)).dy;
    final code = tester.getTopLeft(find.text('ABCD12')).dy;
    expect(quiz, lessThan(count));
    expect(count, lessThan(code));
    expect(tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>)).selected, 10);
    expect(tester.widget<PartySegments<int>>(find.byType(PartySegments<int>)).selected, 30);
    // The choices say it now; the line would say it twice.
    expect(find.byType(GameSummary), findsNothing);
    expect(room.patches, isEmpty);
  });

  testWidgets('each choice is saved as it is made, and Start plays it', (tester) async {
    final (room, _) = await lobby(tester, _Room(settings: _table));
    await tester.tap(find.text('30s'));
    await settle(tester);

    await tester.tap(find.text('15'));
    await settle(tester);
    expect(room.patches, [
      {'nextItemCount': 15},
    ]);
    expect(tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>)).selected, 15);
    await tester.tap(find.text('60s'));
    await settle(tester);
    expect(room.patches.last, {'nextItemSeconds': 60});

    // The whole quiz is no count at all, whichever way it is chosen.
    await tester.tap(find.text('20'));
    await settle(tester);
    expect(room.patches.last, {'nextItemCount': null});
    expect(tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>)).selected, isNull);

    await tester.tap(find.widgetWithText(LammaButton, 'Start the party'));
    await settle(tester);
    expect(room.starts, [('q1', 'party')]);
  });

  for (final mode in ['party', 'classic']) {
    testWidgets('the room settings keep the room, and say nothing about questions ($mode)', (
      tester,
    ) async {
      final (room, _) = await lobby(tester, _Room(settings: _table.copyWith(nextModeId: mode)));
      final before = find.byType(PartySegments<int?>).evaluate().length;
      await tester.tap(find.byTooltip('Room settings'));
      await settle(tester);
      expect(find.byType(PartySegments<int?>).evaluate().length, before);
      await tester.tap(find.text('Save'));
      await settle(tester);
      expect(room.patches.single, isNot(contains('nextItemCount')));
      expect(room.patches.single, isNot(contains('nextItemSeconds')));
    });
  }

  testWidgets('everyone else reads what the host chose', (tester) async {
    await lobby(tester, _Room(settings: _table, host: false));
    expect(find.byType(PartySegments<int?>), findsNothing);
    expect(find.byType(PartySegments<int>), findsNothing);
    expect(find.text('10 questions'), findsOneWidget);
    expect(find.text('30s'), findsOneWidget);
    expect(find.text('Waiting for the host to start'), findsOneWidget);
    expect(find.widgetWithText(LammaButton, 'Start the party'), findsNothing);
  });

  testWidgets('a count above the quiz reads as the whole quiz', (tester) async {
    await lobby(tester, _Room(settings: _table, host: false), quizItems: 7);
    expect(find.text('7 questions'), findsOneWidget);
  });

  testWidgets('a party needs someone to play against, whoever hosts', (tester) async {
    final (room, _) = await lobby(tester, _Room(settings: _table, players: 1));
    final start = tester.widget<LammaButton>(find.widgetWithText(LammaButton, 'Start the party'));
    expect(start.onPressed, isNull);
    expect(find.text('You need at least one player besides you'), findsOneWidget);
    expect(room.starts, isEmpty);
  });

  testWidgets('Start plays what the settings say', (tester) async {
    final (room, _) = await lobby(tester, _Room(settings: _table));
    await tester.tap(find.widgetWithText(LammaButton, 'Start the party'));
    await settle(tester);
    expect(room.starts, [('q1', 'party')]);
    expect(room.patches, isEmpty);
  });

  testWidgets(
    'a premium pack the host cannot open is said in the app’s words, and nothing starts',
    (tester) async {
      const refusal = AckErr<Map<String, dynamic>>(
        code: 'PREMIUM_REQUIRED',
        message: 'This is a premium pack: upgrade to Pro to play it.',
      );
      final (room, nav) = await lobby(tester, _Room(settings: _table, startError: refusal));
      await tester.tap(find.widgetWithText(LammaButton, 'Start the party'));
      await settle(tester);
      expect(room.starts, [('q1', 'party')]);
      // The store is closed to this account: no plan is named and no paywall opens.
      expect(find.text('This one is premium, and not open to your account yet.'), findsOneWidget);
      expect(find.textContaining('Pro'), findsNothing);
      expect(nav, isEmpty);
    },
  );

  testWidgets('a party picked before the table flow is started as one', (tester) async {
    final (room, _) = await lobby(
      tester,
      _Room(
        settings: const RoomSettings(maxPlayers: 8, nextQuizId: 'q1', nextModeId: 'party'),
      ),
    );
    await tester.tap(find.widgetWithText(LammaButton, 'Start the party'));
    await settle(tester);
    expect(room.patches, [
      {'nextPartyFlow': 'table', 'nextHostPlays': true},
    ]);
    expect(room.starts, [('q1', 'party')]);
  });

  testWidgets('another mode keeps its level picker and its own Start', (tester) async {
    final (room, _) = await lobby(
      tester,
      _Room(
        settings: const RoomSettings(maxPlayers: 8, nextQuizId: 'q1', nextModeId: 'classic'),
      ),
    );
    // Its level is in the line under the quiz, and a tap opens the choices.
    expect(find.byType(DifficultyPicker), findsNothing);
    await tester.tap(find.text('Classic').first);
    await settle(tester);
    expect(find.byType(DifficultyPicker), findsOneWidget);
    // Classic has one clock for the whole quiz, so there are no seconds to set.
    expect(find.byType(ItemSecondsOption), findsNothing);
    await tester.tap(find.widgetWithText(LammaButton, 'Play'));
    await settle(tester);
    expect(room.starts, [('q1', 'classic')]);
    expect(room.patches, isEmpty);
  });

  testWidgets('the host changes the quiz from a button under it', (tester) async {
    final (_, nav) = await lobby(tester, _Room(settings: _table));
    await tester.tap(find.widgetWithText(LammaButton, 'Change'));
    await settle(tester);
    expect(nav, [Routes.partyQuizPicker]);
  });

  testWidgets('everyone else has no Change button', (tester) async {
    await lobby(tester, _Room(settings: _table, host: false));
    expect(find.widgetWithText(LammaButton, 'Change'), findsNothing);
  });

  group('the host ended the game', () {
    testWidgets('everyone else is told, and stays in the room', (tester) async {
      final room = _Room(settings: _table, host: false);
      await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.endedByHost);
      await settle(tester);
      expect(find.text('The host ended the game'), findsOneWidget);
      expect(find.text('ABCD12'), findsOneWidget);
      expect(room.starts, isEmpty);
    });

    testWidgets('the host is back in the lobby with nothing to read', (tester) async {
      final room = _Room(settings: _table);
      await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.endedByHost);
      await settle(tester);
      expect(find.text('The host ended the game'), findsNothing);
      expect(find.text('ABCD12'), findsOneWidget);
      expect(room.starts, isEmpty);
    });
  });

  group('the mode', () {
    testWidgets('is changed under the quiz, and speed plays at the host’s seconds', (tester) async {
      final (room, _) = await lobby(tester, _Room(settings: _table.copyWith(nextItemSeconds: 45)));
      await tester.tap(find.text('10 questions'));
      await settle(tester);
      await pick(tester, find.text('Speed'));
      expect(room.patches, [
        {'nextModeId': 'speed-run', 'nextItemSeconds': 45},
      ]);
      expect(find.text('45 seconds for each question.'), findsOneWidget);
      await tester.tap(find.widgetWithText(LammaButton, 'Play'));
      await settle(tester);
      expect(room.starts, [('q1', 'speed-run')]);
      expect(room.patches, hasLength(1));
    });

    testWidgets('stays when the pack changes, and can be changed there and then', (tester) async {
      final (room, _) = await lobby(
        tester,
        _Room(settings: _table.copyWith(nextModeId: 'speed-run')),
      );
      await tester.tap(find.widgetWithText(LammaButton, 'Change'));
      await settle(tester);
      _popTop(tester, _otherPack);
      await settle(tester);
      expect(room.patches.single, containsPair('nextQuizId', 'q2'));
      expect(room.patches.single, containsPair('nextModeId', 'speed-run'));
      expect(room.patches.single, containsPair('nextItemSeconds', 30));
      expect(find.text('Game mode'), findsOneWidget);
      await pick(tester, find.widgetWithText(ModeChip, 'Classic'));
      expect(room.patches.last, {'nextModeId': 'classic'});
    });

    testWidgets('becomes a party when the new pack does not have it', (tester) async {
      final (room, _) = await lobby(
        tester,
        _Room(settings: _table.copyWith(nextModeId: 'speed-run')),
      );
      await tester.tap(find.widgetWithText(LammaButton, 'Change'));
      await settle(tester);
      _popTop(tester, _otherPack.copyWith(format: QuizFormat.multipleChoice));
      await settle(tester);
      expect(room.patches.single, containsPair('nextModeId', 'party'));
      expect(room.patches.single, containsPair('nextPartyFlow', 'table'));
    });

    testWidgets('a speed room made with no seconds starts with the ones its lobby shows', (
      tester,
    ) async {
      final (room, _) = await lobby(
        tester,
        _Room(
          settings: const RoomSettings(maxPlayers: 8, nextQuizId: 'q1', nextModeId: 'speed-run'),
        ),
      );
      await tester.tap(find.widgetWithText(LammaButton, 'Play'));
      await settle(tester);
      expect(room.patches, [
        {'nextItemSeconds': 30},
      ]);
      expect(room.starts, [('q1', 'speed-run')]);
    });

    testWidgets('everyone else reads it, and how it is played', (tester) async {
      await lobby(tester, _Room(settings: _table.copyWith(nextModeId: 'speed-run'), host: false));
      expect(find.text('Speed'), findsNWidgets(2));
      expect(find.textContaining('Speed wins'), findsOneWidget);
      expect(find.text('30 seconds for each question.'), findsOneWidget);
      expect(find.text('Game mode'), findsNothing);
    });
  });

  group('another pack after a party', () {
    testWidgets('the host picks a pack and is back in the lobby with it: nothing starts yet', (
      tester,
    ) async {
      final room = _Room(settings: _table);
      final (_, nav) = await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      expect(nav, [Routes.roomMatch('m1', roomId: 'r1', party: true)]);

      _popTop(tester, MatchExit.change);
      await settle(tester);
      expect(nav.last, Routes.partyQuizPicker);
      _popTop(tester, _otherPack);
      await settle(tester);

      expect(room.patches, hasLength(1));
      expect(room.patches.single, containsPair('nextQuizId', 'q2'));
      expect(room.patches.single, containsPair('nextModeId', 'party'));
      // Ten questions do not fit a pack of six: it is played whole.
      expect(room.patches.single, containsPair('nextItemCount', null));
      expect(room.patches.single, containsPair('nextItemSeconds', 30));
      expect(room.starts, isEmpty);
      expect(find.text('Cairo street food'), findsOneWidget);
      expect(find.text('ABCD12'), findsOneWidget);
      // The length and the timer were chosen for the last pack: they are open to set again.
      expect(find.byType(ItemCountOption), findsOneWidget);
      expect(find.byType(ItemSecondsOption), findsOneWidget);
    });

    testWidgets('the host sets the new pack’s game, then starts it', (tester) async {
      final room = _Room(settings: _table);
      await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.change);
      await settle(tester);
      _popTop(tester, _otherPack);
      await settle(tester);

      // A pack of six offers five or all of it.
      final counts = tester.widget<PartySegments<int?>>(find.byType(PartySegments<int?>));
      expect(counts.selected, isNull);
      expect(counts.disabled, {10, 15, 20});
      await tester.tap(find.text('5'));
      await tester.tap(find.text('45s'));
      await settle(tester);
      expect(room.patches.skip(1), [
        {'nextItemCount': 5},
        {'nextItemSeconds': 45},
      ]);
      expect(room.starts, isEmpty);
      await tester.ensureVisible(find.text('Typing'));
      await tester.tap(find.text('Typing'));
      await settle(tester);
      expect(room.patches.last, {'nextAnswerWay': 'typing'});

      await tester.tap(find.widgetWithText(LammaButton, 'Start the party'));
      await settle(tester);
      expect(room.starts, [('q2', 'party')]);
    });

    testWidgets('backing out of the picker keeps everyone in the lobby', (tester) async {
      final room = _Room(settings: _table);
      final (_, nav) = await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.change);
      await settle(tester);
      _popTop(tester, null);
      await settle(tester);

      expect(room.patches, isEmpty);
      expect(room.starts, isEmpty);
      expect(find.text('ABCD12'), findsOneWidget);
      expect(find.byType(ItemCountOption), findsNothing);
      expect(nav, hasLength(2));
    });

    testWidgets('an auto-rematch waits while the host picks, then stays on', (tester) async {
      final room = _Room(
        settings: _table.copyWith(autoRematch: true),
        rematchAt: DateTime.now().add(const Duration(seconds: 20)),
      );
      await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.change);
      await settle(tester);
      // The countdown would replay the last pack under the picker.
      expect(room.patches, [
        {'autoRematch': false},
      ]);
      _popTop(tester, _otherPack);
      await settle(tester);

      expect(room.patches.last, containsPair('autoRematch', true));
      expect(room.patches.last, containsPair('nextQuizId', 'q2'));
      expect(room.starts, isEmpty);
    });

    testWidgets('Play again keeps the pack', (tester) async {
      final room = _Room(settings: _table);
      await lobby(tester, room);
      room.matchStarts('m1');
      await settle(tester);
      _popTop(tester, MatchExit.again);
      await settle(tester);
      expect(room.patches, isEmpty);
      expect(room.starts, [('q1', 'party')]);
    });
  });

  testWidgets('a running party opens on the party screens', (tester) async {
    final (_, nav) = await lobby(tester, _Room(settings: _table, matchId: 'm1'));
    // The match id is already in the session when the lobby mounts, so nothing
    // is pushed for it; a new one is.
    expect(nav, isEmpty);
  });

  for (final locale in [en, arEG]) {
    testWidgets('a big room fits a narrow phone at a large text size (${locale.toLanguageTag()})', (
      tester,
    ) async {
      await lobby(
        tester,
        _Room(settings: _table, players: 20),
        locale: locale,
        stressed: true,
        quizItems: 12,
      );
      expect(tester.takeException(), isNull);
      // With the game's choices open too.
      await tester.tap(
        find.descendant(of: find.byType(GameSummary), matching: find.byType(Icon)).first,
      );
      await settle(tester);
      expect(find.byType(ItemCountOption), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.widgetList<GlassPane>(find.byType(GlassPane)).where((p) => p.hero),
        hasLength(1),
      );
      expectNoEmojiText(tester);
    });
  }
}
