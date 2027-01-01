import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/app_mode/app_mode_controller.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/games/data/games_repository.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/features/games/presentation/game_look.dart';
import 'package:lamma/features/games/presentation/game_screen.dart';
import 'package:lamma/features/games/presentation/games_shelf.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Games extends Mock implements GamesRepository;

class _Rooms extends Mock implements RoomsRepository;

GameEntry _entry(
  GameKey game, {
  bool solo = true,
  bool room = true,
  List<GameSet> sets = const [],
}) => GameEntry(
  key: game.wire,
  mode: GameMode(id: 'mode-${game.wire}', slug: game.wire),
  // A game on a board has no pack.
  quizId: game.board == null ? 'pack-${game.wire}' : null,
  solo: solo,
  room: room,
  sets: sets,
);

final _shelf = [for (final g in GameKey.values) _entry(g)];

void main() {
  late _Games games;
  late _Rooms rooms;

  setUp(() {
    games = _Games();
    rooms = _Rooms();
    when(() => games.list()).thenAnswer((_) async => _shelf);
    when(
      () => rooms.create(
        title: any(named: 'title'),
        lang: any(named: 'lang'),
        visibility: any(named: 'visibility'),
        settings: any(named: 'settings'),
      ),
    ).thenAnswer(
      (_) async => const RoomState(
        room: Room(id: 'room9', code: '482913'),
      ),
    );
  });

  List<dynamic> overrides({
    Set<GameKey> on = const {GameKey.whereIsIt, GameKey.hiddenPicture},
    AppMode side = AppMode.solo,
  }) => [
    gamesRepositoryProvider.overrideWithValue(games),
    roomsRepositoryProvider.overrideWithValue(rooms),
    effectiveAppModeProvider.overrideWithValue(side),
    for (final g in GameKey.values) flagProvider(g.flag).overrideWithValue(on.contains(g)),
  ];

  test('a game is known by its mode, its key and the tag on its pack', () {
    expect(GameKey.of('where-is-it'), GameKey.whereIsIt);
    expect(GameKey.of('classic'), isNull);
    expect(GameKey.of(null), isNull);
    expect(GameKey.ofTags(['topic', 'game:hidden-picture']), GameKey.hiddenPicture);
    expect(GameKey.ofTags(['game:not-yet-built']), isNull);
    expect(GameKey.ofTags(['topic']), isNull);
  });

  test('every game is off until the server says on', () {
    for (final g in GameKey.values) {
      expect(FeatureFlags.defaultOff, contains(g.flag));
    }
  });

  group('on Home', () {
    testWidgets('the games are on the shelf, and each opens its own page', (tester) async {
      final nav = await pumpScreen(
        tester,
        const SingleChildScrollView(child: SoloGamesSection()),
        overrides: overrides(),
      );
      expect(find.byType(GameCard), findsNWidgets(2));
      await tester.tap(find.byKey(const ValueKey('game-hidden-picture')));
      await settle(tester);
      expect(nav, [Routes.game('hidden-picture')]);
    });

    testWidgets('only what is on, and only what can be played alone', (tester) async {
      when(() => games.list()).thenAnswer(
        (_) async => [
          _entry(GameKey.whereIsIt),
          _entry(GameKey.hiddenPicture, solo: false),
          const GameEntry(
            key: 'from-a-later-server',
            mode: GameMode(id: 'x', slug: 'x'),
            quizId: 'x',
          ),
        ],
      );
      await pumpScreen(
        tester,
        const SingleChildScrollView(child: SoloGamesSection()),
        overrides: overrides(),
      );
      expect(find.byType(GameCard), findsOneWidget);
      expect(find.byKey(const ValueKey('game-where-is-it')), findsOneWidget);
    });

    testWidgets('nothing at all, and no call, while every switch is off', (tester) async {
      await pumpScreen(
        tester,
        const SingleChildScrollView(child: SoloGamesSection()),
        overrides: overrides(on: const {}),
      );
      expect(find.byType(SectionHeader), findsNothing);
      verifyNever(() => games.list());
    });

    testWidgets('a server with no shelf shows no games and no error', (tester) async {
      when(() => games.list()).thenThrow(
        const ApiHttpError(ErrorEnvelope(statusCode: 404, code: 'NOT_FOUND', message: '')),
      );
      await pumpScreen(
        tester,
        const SingleChildScrollView(child: SoloGamesSection()),
        overrides: overrides(),
      );
      expect(find.byType(GameCard), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  for (final game in GameKey.values) {
    for (final locale in [en, arEG]) {
      testWidgets('${game.wire} says how it is played before it starts ($locale)', (tester) async {
        final nav = await pumpScreen(
          tester,
          GameScreen(game: game),
          locale: locale,
          motion: MotionScale.full,
          overrides: overrides(on: {game}),
        );
        final l10n = await L10n.delegate.load(locale);
        for (final step in game.steps(l10n)) {
          expect(find.text(step.text), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('game-alone')));
        await tester.pump(const Duration(milliseconds: 400));
        expect(nav, [
          if (game.board == null)
            Routes.play('pack-${game.wire}', game.wire)
          else
            Routes.gamePlay(game.wire),
        ]);
      });
    }
  }

  testWidgets('with friends makes a room set to the game and goes to its lobby', (tester) async {
    final nav = await pumpScreen(
      tester,
      const GameScreen(game: GameKey.whereIsIt),
      overrides: overrides(side: AppMode.party),
    );
    final buttons = tester.widgetList<LammaButton>(
      find.byWidgetPredicate((w) => w is LammaButton && w.key is ValueKey),
    );
    // Coming from the party side, friends lead.
    expect(buttons.first.key, const ValueKey('game-friends'));
    expect(buttons.first.kind, LammaButtonKind.primary);
    await tester.tap(find.byKey(const ValueKey('game-friends')));
    await settle(tester);
    final settings = verify(
      () => rooms.create(
        title: any(named: 'title'),
        lang: any(named: 'lang'),
        visibility: any(named: 'visibility'),
        settings: captureAny(named: 'settings'),
      ),
    ).captured.single;
    expect(settings, {'nextQuizId': 'pack-where-is-it', 'nextModeId': 'where-is-it'});
    expect(nav, [Routes.room('room9')]);
  });

  testWidgets('a room for a game on a board is made with the game and no quiz', (tester) async {
    final nav = await pumpScreen(
      tester,
      const GameScreen(game: GameKey.memoryPairs),
      overrides: overrides(on: {GameKey.memoryPairs}),
    );
    await tester.tap(find.byKey(const ValueKey('game-friends')));
    await settle(tester);
    final settings = verify(
      () => rooms.create(
        title: any(named: 'title'),
        lang: any(named: 'lang'),
        visibility: any(named: 'visibility'),
        settings: captureAny(named: 'settings'),
      ),
    ).captured.single;
    expect(settings, {'nextModeId': 'memory-pairs'});
    expect(nav, [Routes.room('room9')]);
  });

  testWidgets('a game switched off says so instead of showing a way in', (tester) async {
    await pumpScreen(
      tester,
      const GameScreen(game: GameKey.hiddenPicture),
      overrides: overrides(on: {GameKey.whereIsIt}),
    );
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byKey(const ValueKey('game-alone')), findsNothing);
    expect(find.byKey(const ValueKey('game-friends')), findsNothing);
  });

  group('an extra set', () {
    const egypt = GameSet(key: 'egypt', name: 'Around Egypt', quizId: 'pack-egypt');
    const market = GameSet(key: 'market', name: 'At the market');

    Future<NavLog> open(WidgetTester tester, GameEntry entry, {required bool opened}) {
      when(() => games.list()).thenAnswer((_) async => [entry]);
      return pumpScreen(
        tester,
        GameScreen(game: entry.game!),
        overrides: [
          ...overrides(on: {entry.game!}),
          entitlementsProvider.overrideWith(
            (ref) async => Entitlements(capabilities: {Capability.premiumPacks: opened}),
          ),
        ],
      );
    }

    Future<void> tap(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await settle(tester);
    }

    Map<String, dynamic> made() =>
        verify(
              () => rooms.create(
                title: any(named: 'title'),
                lang: any(named: 'lang'),
                visibility: any(named: 'visibility'),
                settings: captureAny(named: 'settings'),
              ),
            ).captured.single
            as Map<String, dynamic>;

    testWidgets('of a pack is played alone and in a room as that pack', (tester) async {
      final nav = await open(tester, _entry(GameKey.whereIsIt, sets: const [egypt]), opened: true);
      await tap(tester, 'set-egypt');
      await tap(tester, 'game-alone');
      expect(nav, [Routes.play('pack-egypt', 'where-is-it')]);
    });

    testWidgets('of a pack makes its room with that pack', (tester) async {
      await open(tester, _entry(GameKey.whereIsIt, sets: const [egypt]), opened: true);
      await tap(tester, 'set-egypt');
      await tap(tester, 'game-friends');
      expect(made(), {'nextQuizId': 'pack-egypt', 'nextModeId': 'where-is-it'});
    });

    testWidgets('of a game with no quiz is asked for by its key', (tester) async {
      final nav = await open(
        tester,
        _entry(GameKey.spotTheDifference, sets: const [market]),
        opened: true,
      );
      await tap(tester, 'set-market');
      await tap(tester, 'game-alone');
      expect(nav, [Routes.gamePlay('spot-the-difference', set: 'market')]);
    });

    testWidgets('the plan does not open stays shut, and the game is as it was', (tester) async {
      final nav = await open(tester, _entry(GameKey.whereIsIt, sets: const [egypt]), opened: false);
      await tap(tester, 'set-egypt');
      // The store is closed: what it is, and no word of a plan or a price.
      expect(find.textContaining('Pro'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      await tap(tester, 'game-alone');
      expect(nav, [Routes.play('pack-where-is-it', 'where-is-it')]);
    });

    testWidgets('for a room alone takes the solo button away while it is picked', (tester) async {
      await open(
        tester,
        _entry(
          GameKey.drawAndGuess,
          sets: const [GameSet(key: 'masri', name: 'Masri', solo: false)],
        ),
        opened: true,
      );
      expect(find.byKey(const ValueKey('game-alone')), findsOneWidget);
      await tap(tester, 'set-masri');
      expect(find.byKey(const ValueKey('game-alone')), findsNothing);
      await tap(tester, 'game-friends');
      expect(made(), {'nextModeId': 'draw-and-guess', 'nextGameSet': 'masri'});
    });

    testWidgets('no list of sets for a game that has none', (tester) async {
      await open(tester, _entry(GameKey.whereIsIt), opened: true);
      expect(find.byKey(const ValueKey('set-own')), findsNothing);
    });
  });
}
