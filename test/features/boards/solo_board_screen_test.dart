import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/media/picture_cache.dart';
import 'package:lamma/features/boards/data/boards_repository.dart';
import 'package:lamma/features/boards/domain/board_models.dart';
import 'package:lamma/features/boards/presentation/memory_board.dart';
import 'package:lamma/features/boards/presentation/quick_eye_board.dart';
import 'package:lamma/features/boards/presentation/solo_board_screen.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show hashKey, normalize;
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Boards extends Mock implements BoardsRepository;

class _NoPictures extends PictureCache {
  const _NoPictures();

  @override
  Future<void> warm(Iterable<String> links) async {}
}

const _deal = [
  ['🍉', '🍌', '🍋'],
  ['🐬', '🍌', '🎈'],
];

Map<String, dynamic> _dealt(GameKey game) => switch (game) {
  GameKey.quickEye => {
    'deals': [for (var i = 0; i < 5; i++) _deal],
    'limitMs': 60000,
    'freezeMs': 2000,
  },
  GameKey.spotTheDifference => {
    'photo': {
      'id': 'p',
      'width': 960,
      'height': 640,
      'media': [
        for (final id in const ['a', 'b'])
          {
            'id': id,
            'assetId': id,
            'kind': 'image',
            'status': 'READY',
            'url': 'https://t/$id.webp',
            'variants': {'800': 'https://t/$id.webp'},
          },
      ],
    },
    'limitMs': 60000,
    'total': 5,
  },
  GameKey.drawAndGuess => {
    'itemMs': 25000,
    'side': 255,
    'salt': 's',
    'credit': 'Quick, Draw! by Google, CC BY 4.0',
    'doodles': [
      {
        'lines': [
          [10, 10, 200, 200],
        ],
        'letters': {
          'ar': [3],
          'en': [3],
        },
        'keys': <String>[],
      },
    ],
  },
  _ => {
    'cards': [for (var i = 0; i < 16; i++) <String, dynamic>{}],
    'total': 8,
    'limitMs': null,
  },
};

void main() {
  late _Boards repo;

  setUpAll(() => registerFallbackValue(BoardKind.quickEye));

  setUp(() => repo = _Boards());

  Future<void> start(WidgetTester tester, GameKey game, {Locale locale = en}) async {
    when(() => repo.start(any())).thenAnswer((_) async => {'playId': 'p1', ..._dealt(game)});
    await pumpScreen(
      tester,
      SoloBoardScreen(game: game),
      locale: locale,
      overrides: [
        boardsRepositoryProvider.overrideWithValue(repo),
        pictureCacheProvider.overrideWithValue(const _NoPictures()),
      ],
    );
  }

  for (final game in GameKey.values.where((g) => g.board != null)) {
    for (final locale in [en, arEG]) {
      testWidgets('${game.wire} counts down, then opens its board ($locale)', (tester) async {
        await start(tester, game, locale: locale);
        expect(find.byKey(const ValueKey('ready')), findsOneWidget);
        expect(find.byKey(const ValueKey('playing')), findsNothing);
        await tester.pump(const Duration(seconds: 4));
        expect(find.byKey(const ValueKey('playing')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('Quick Eye: a point on screen, then the result with a new best', (tester) async {
    when(() => repo.finish(any(), taps: any(named: 'taps'))).thenAnswer(
      (_) async =>
          const BoardResult(score: 1, correct: 1, total: 1, xp: 6, previousBest: 0, record: true),
    );
    await start(tester, GameKey.quickEye);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(QuickEyeBoard), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('🍌').first);
    await settle(tester);
    expect(tester.widget<CountUp>(find.byType(CountUp)).value, 1);
    await tester.pump(const Duration(seconds: 60));
    await settle(tester);
    final taps = verify(() => repo.finish('p1', taps: captureAny(named: 'taps'))).captured.single;
    expect([for (final t in taps as List<EyeTap>) t.symbol], ['🍌']);
    expect(find.byKey(const ValueKey('done')), findsOneWidget);
    expect(find.text('New best!'), findsOneWidget);

    // Again deals a new game.
    await tester.tap(find.byKey(const ValueKey('board-again')));
    await tester.pump();
    verify(() => repo.start(BoardKind.quickEye)).called(2);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Memory: a card shows what the server says is under it', (tester) async {
    when(() => repo.move(any(), any())).thenAnswer(
      (_) async => {
        'status': 'open',
        'card': 3,
        'face': {'kind': 'clue', 'text': 'Yellow and bent'},
      },
    );
    await start(tester, GameKey.memoryPairs);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byType(MemoryBoard), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('memory-3')));
    await settle(tester);
    verify(() => repo.move('p1', {'card': 3})).called(1);
    expect(find.text('Yellow and bent'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Draw and guess: send after a name that was taken as it was typed', (tester) async {
    final reply = Completer<Map<String, dynamic>>();
    when(() => repo.move(any(), any())).thenAnswer((_) => reply.future);
    final dealt = _dealt(GameKey.drawAndGuess);
    final doodle = {
      ...(dealt['doodles']! as List<dynamic>).single as Map<String, dynamic>,
      'keys': [hashKey(normalize('cat'), 's')],
    };
    when(() => repo.start(any())).thenAnswer(
      (_) async => {
        'playId': 'p1',
        ...dealt,
        'doodles': [doodle, doodle],
      },
    );
    await pumpScreen(
      tester,
      const SoloBoardScreen(game: GameKey.drawAndGuess),
      overrides: [boardsRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.enterText(find.byType(TextField), 'cat');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(find.byType(SnackBar), findsNothing);
    reply.complete({
      'status': 'right',
      'points': 90,
      'word': {'ar': 'قطة', 'en': 'Cat'},
    });
    await settle(tester);
    // And once more, on a doodle that is named.
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await settle(tester);
    expect(find.byType(SnackBar), findsNothing);
    verify(() => repo.move('p1', any())).called(1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Draw and guess: a name typed while a wrong one is judged is taken', (tester) async {
    final wrong = Completer<Map<String, dynamic>>();
    when(() => repo.move(any(), any())).thenAnswer((i) async {
      final move = i.positionalArguments[1] as Map<String, dynamic>;
      return move['text'] == 'dog'
          ? await wrong.future
          : {
              'status': 'right',
              'points': 90,
              'word': {'ar': 'قطة', 'en': 'Cat'},
            };
    });
    final dealt = _dealt(GameKey.drawAndGuess);
    final doodle = {
      ...(dealt['doodles']! as List<dynamic>).single as Map<String, dynamic>,
      'keys': [hashKey(normalize('cat'), 's')],
    };
    when(() => repo.start(any())).thenAnswer(
      (_) async => {
        'playId': 'p1',
        ...dealt,
        'doodles': [doodle],
      },
    );
    await pumpScreen(
      tester,
      const SoloBoardScreen(game: GameKey.drawAndGuess),
      overrides: [boardsRepositoryProvider.overrideWithValue(repo)],
    );
    await tester.pump(const Duration(seconds: 4));
    await tester.enterText(find.byType(TextField), 'dog');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'cat');
    wrong.complete({'status': 'wrong'});
    await settle(tester);
    expect(find.textContaining('Cat'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a game that could not be dealt offers another try', (tester) async {
    when(() => repo.start(any())).thenThrow(Exception('offline'));
    await pumpScreen(
      tester,
      const SoloBoardScreen(game: GameKey.quickEye),
      overrides: [
        boardsRepositoryProvider.overrideWithValue(repo),
        pictureCacheProvider.overrideWithValue(const _NoPictures()),
      ],
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('failed')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
