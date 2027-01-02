import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/media/picture_cache.dart';
import 'package:lamma/features/boards/data/boards_repository.dart';
import 'package:lamma/features/boards/data/solo_board_controller.dart';
import 'package:lamma/features/boards/domain/board_models.dart';
import 'package:lamma/features/dares/data/dares_repository.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show hashKey, normalize;
import 'package:mocktail/mocktail.dart';

class _Boards extends Mock implements BoardsRepository;

class _Pictures extends Mock implements PictureCache;

class _Dares extends Mock implements DaresRepository;

const _deals = [
  [
    ['🐈', '⚽', '🍕'],
    ['🎈', '🐈', '🍉'],
  ],
  [
    ['🚗', '⚽', '🍋'],
    ['🎈', '🍋', '🍉'],
  ],
  [
    ['🚗', '🦁', '🍋'],
    ['🦁', '🎈', '🍉'],
  ],
];

void main() {
  late _Boards repo;
  late _Pictures pictures;

  setUpAll(() {
    registerFallbackValue(BoardKind.quickEye);
    registerFallbackValue(<String, dynamic>{});
  });

  setUp(() {
    repo = _Boards();
    pictures = _Pictures();
    when(() => pictures.warm(any())).thenAnswer((_) async {});
    when(() => repo.finish(any(), taps: any(named: 'taps')))
        .thenAnswer((_) async => const BoardResult(score: 7, correct: 2, total: 3));
  });

  /// Runs [body] with the game dealt; time is the test's.
  Future<void> play(
    WidgetTester time,
    BoardKind game,
    Map<String, dynamic> dealt,
    Future<void> Function(SoloBoardController play, SoloBoard Function() state) body,
  ) async {
    when(() => repo.start(game)).thenAnswer((_) async => {'playId': 'p1', ...dealt});
    final c = ProviderContainer(
      overrides: [
        boardsRepositoryProvider.overrideWithValue(repo),
        pictureCacheProvider.overrideWithValue(pictures),
      ],
    );
    final provider = soloBoardControllerProvider(game);
    c.listen(provider, (_, _) {});
    await time.pump();
    expect(c.read(provider).stage, SoloStage.ready);
    await time.pump(SoloBoardController.count);
    expect(c.read(provider).stage, SoloStage.playing);
    await body(c.read(provider.notifier), () => c.read(provider));
    c.dispose();
  }

  group('Quick Eye', () {
    const dealt = {'deals': _deals, 'limitMs': 60000, 'freezeMs': 2000, 'best': 9};

    testWidgets('a right tap is a point and, a beat later, the next two cards', (time) async {
      await play(time, BoardKind.quickEye, dealt, (play, state) async {
        expect(state().best, 9);
        expect(play.tapPicture('🐈'), BoardTap.right);
        expect((state().score, state().board.shared), (1, '🐈'));
        // The deal is over: a tap in the beat between two is not one.
        expect(play.tapPicture('⚽'), BoardTap.ignored);
        await time.pump(SoloBoardController.eyeBeat);
        expect(state().board.cards, _deals[1]);
        expect(state().board.shared, isNull);
      });
    });

    test('the beat is never shorter than the server lets a tap follow', () {
      expect(SoloBoardController.eyeBeat.inMilliseconds, greaterThanOrEqualTo(250));
    });

    testWidgets('a wrong tap waits two seconds, and every tap goes to the server', (time) async {
      await play(time, BoardKind.quickEye, dealt, (play, state) async {
        await time.pump(const Duration(seconds: 1));
        expect(play.tapPicture('⚽'), BoardTap.wrong);
        expect(play.tapPicture('🐈'), BoardTap.ignored);
        await time.pump(const Duration(milliseconds: 2100));
        // The clock the freeze is read on does not move in a test; the next deal would.
        await time.pump(const Duration(seconds: 60));
        expect(state().stage, SoloStage.done);
        final taps =
            verify(() => repo.finish('p1', taps: captureAny(named: 'taps'))).captured.single
                as List<EyeTap>;
        expect(taps.single.symbol, '⚽');
        expect(state().result?.score, 7);
      });
    });

    testWidgets('the last deal ends it before the minute is up', (time) async {
      await play(time, BoardKind.quickEye, dealt, (play, state) async {
        for (final s in ['🐈', '🍋', '🦁']) {
          expect(play.tapPicture(s), BoardTap.right);
          await time.pump(SoloBoardController.eyeBeat);
        }
        expect(state().stage, SoloStage.done);
      });
    });
  });

  group('Spot the difference', () {
    const dealt = {
      'limitMs': 90000,
      'freezeMs': 3000,
      'total': 5,
      'photo': {'id': 'fruit', 'width': 960, 'height': 640, 'media': <dynamic>[]},
    };
    Map<String, dynamic> right(int i, {bool done = false}) => {
      'status': 'right',
      'spot': {'spot': i, 'x': 0.1 * i, 'y': 0.5, 'r': 0.04},
      'done': done,
    };

    testWidgets('the server is told when the photos are up, and judges each tap', (time) async {
      when(() => repo.move('p1', any())).thenAnswer((_) async => {'status': 'ready'});
      await play(time, BoardKind.differences, dealt, (play, state) async {
        verify(() => repo.move('p1', {'ready': true})).called(1);
        for (var i = 0; i < 5; i++) {
          when(() => repo.move('p1', {'x': 0.5, 'y': 0.5})).thenAnswer((_) async => right(i));
          BoardTap? got;
          unawaited(play.tapPhoto(0.5, 0.5).then((t) => got = t));
          await time.pump();
          expect(got, BoardTap.right);
        }
        expect(state().board.found, hasLength(5));
        expect(state().stage, SoloStage.done);
      });
    });

    testWidgets('a miss freezes, and a tap meanwhile is not sent', (time) async {
      when(() => repo.move('p1', any())).thenAnswer((_) async => {'status': 'ready'});
      await play(time, BoardKind.differences, dealt, (play, state) async {
        when(() => repo.move('p1', {'x': 0.9, 'y': 0.9}))
            .thenAnswer((_) async => {'status': 'wrong', 'freezeMs': 3000});
        await play.tapPhoto(0.9, 0.9);
        await time.pump();
        expect(state().board.frozenAt(DateTime.now()), isTrue);
        await play.tapPhoto(0.9, 0.9);
        await time.pump();
        verify(() => repo.move('p1', {'x': 0.9, 'y': 0.9})).called(1);
      });
    });

    testWidgets('the pictures are waited for with the cache the app uses', (time) async {
      const photo = {'id': 'p', 'media': <Object>[]};
      when(() => repo.start(BoardKind.differences))
          .thenAnswer((_) async => {'playId': 'p1', 'photo': photo, 'limitMs': 90000});
      final c = ProviderContainer(overrides: [boardsRepositoryProvider.overrideWithValue(repo)]);
      final provider = soloBoardControllerProvider(BoardKind.differences);
      c.listen(provider, (_, _) {});
      await time.pump();
      expect(c.read(provider).error, isNull);
      expect(c.read(provider).stage, SoloStage.ready);
      c.dispose();
    });
  });

  testWidgets('a tap on a photo waits for the call that starts its clock', (time) async {
    final ready = Completer<Map<String, dynamic>>();
    when(() => repo.move(any(), any())).thenAnswer((i) async {
      final move = i.positionalArguments[1] as Map<String, dynamic>;
      return move['ready'] == true ? await ready.future : {'status': 'wrong', 'freezeMs': 3000};
    });
    const dealt = {
      'photo': {'id': 'p', 'media': <Object>[]},
      'limitMs': 90000,
    };
    await play(time, BoardKind.differences, dealt, (play, state) async {
      final tap = play.tapPhoto(0.5, 0.5);
      await time.pump();
      verifyNever(() => repo.move('p1', {'x': 0.5, 'y': 0.5}));
      ready.complete({'status': 'ready'});
      expect(await tap, BoardTap.wrong);
    });
  });

  group('Memory', () {
    const dealt = {
      'limitMs': null,
      'total': 2,
      'cards': [<String, dynamic>{}, <String, dynamic>{}, <String, dynamic>{}, <String, dynamic>{}],
    };
    void answer(int card, String art, {bool? pair, bool done = false}) =>
        when(() => repo.move('p1', {'card': card})).thenAnswer(
          (_) async => {
            'status': 'open',
            'card': card,
            'face': {'kind': 'picture', 'art': art},
            'pair': pair,
            'done': done,
          },
        );

    testWidgets(
      'two that do not match close by themselves; a pair stays, and the last one ends it',
      (time) async {
        await play(time, BoardKind.memory, dealt, (play, state) async {
          expect(state().endsAt, isNull);
          answer(0, '🦁');
          answer(1, '🍕', pair: false);
          await play.turnCard(0);
          await time.pump();
          await play.turnCard(1);
          await time.pump();
          expect(state().turns, 1);
          expect(state().board.open, [0, 1]);
          await time.pump(SoloBoardController.closeAfter);
          expect(state().board.open, isEmpty);
          expect(state().board.table.every((c) => c.face == null), isTrue);

          answer(2, '🦁', pair: true);
          await play.turnCard(0);
          await time.pump();
          await play.turnCard(2);
          await time.pump();
          expect(state().score, 1);
          expect(state().board.table[2].takenBy, SoloBoard.me);

          answer(1, '🍕');
          answer(3, '🍕', pair: true, done: true);
          await play.turnCard(1);
          await time.pump();
          await play.turnCard(3);
          await time.pump();
          expect(state().stage, SoloStage.done);
          expect(state().turns, 3);
        });
      },
    );
  });

  group('Draw and guess', () {
    const salt = 's1';
    Map<String, dynamic> dealt() => {
      'limitMs': null,
      'itemMs': 25000,
      'total': 2,
      'side': 255,
      'credit': 'Quick, Draw! by Google, CC BY 4.0',
      'salt': salt,
      'doodles': [
        for (final name in const ['قطة', 'سمكة'])
          {
            'lines': [
              [0, 0, 100, 100],
            ],
            'letters': {
              'ar': [name.length],
              'en': [3],
            },
            'keys': [hashKey(normalize(name), salt)],
          },
      ],
    };
    void answer(Map<String, dynamic> d) =>
        when(() => repo.move(any(), any())).thenAnswer((_) async => d);
    List<dynamic> sent() => verify(() => repo.move('p1', captureAny())).captured;

    testWidgets('a name is taken as it is typed, and the next doodle comes by itself', (
      time,
    ) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        answer({
          'status': 'right',
          'points': 90,
          'word': {'ar': 'قطة', 'en': 'Cat'},
          'done': false,
        });
        expect(await play.typeDoodle('قط'), BoardTap.ignored);
        verifyNever(() => repo.move(any(), any()));
        expect(await play.typeDoodle('قطه'), BoardTap.right);
        expect(sent().single, containsPair('item', 0));
        expect(state().score, 90);
        expect(state().named, isTrue);
        expect(state().word?.ar, 'قطة');
        // Nothing more is sent for a doodle that is named.
        expect(await play.typeDoodle('قطة'), BoardTap.ignored);
        await time.pump(SoloBoardController.nameShown);
        expect(state().board.round, 1);
        expect(state().named, isFalse);
        expect(state().word, isNull);
      });
    });

    testWidgets('a wrong name costs nothing but time', (time) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        answer({'status': 'wrong'});
        expect(await play.sendDoodle('كلب'), BoardTap.wrong);
        answer({'status': 'close'});
        expect(await play.sendDoodle('قطر'), BoardTap.close);
        expect(state().board.round, 0);
        expect(state().named, isFalse);
        expect(state().endsAt, isNotNull);
      });
    });

    testWidgets('time up and giving up both show the name, and the last one ends it', (time) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        answer({
          'status': 'passed',
          'points': 0,
          'word': {'ar': 'قطة', 'en': 'Cat'},
          'done': false,
        });
        await time.pump(const Duration(seconds: 25));
        expect(sent().single, containsPair('pass', true));
        expect(state().word?.en, 'Cat');
        expect(state().gained, 0);
        await time.pump(SoloBoardController.nameShown);
        unawaited(play.passDoodle());
        await time.pump();
        await time.pump(SoloBoardController.nameShown);
        await time.pump();
        expect(state().stage, SoloStage.done);
      });
    });

    testWidgets('a name that could not be sent can be sent again, and its time goes on', (
      time,
    ) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        when(() => repo.move(any(), any())).thenThrow(StateError('offline'));
        await expectLater(play.sendDoodle('قطة'), throwsStateError);
        expect(state().named, isFalse);
        answer({
          'status': 'right',
          'points': 60,
          'word': {'ar': 'قطة', 'en': 'Cat'},
          'done': false,
        });
        expect(await play.sendDoodle('قطة'), BoardTap.right);
        expect(state().score, 60);
      });
    });

    testWidgets('a game goes on when the server cannot be asked at all', (time) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        when(() => repo.move(any(), any())).thenThrow(StateError('offline'));
        await play.passDoodle();
        expect(state().named, isTrue);
        expect(state().word, isNull);
        await time.pump(SoloBoardController.nameShown);
        expect(state().board.round, 1);
      });
    });

    testWidgets('send pressed while the name typed is on its way changes nothing', (time) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        final reply = Completer<Map<String, dynamic>>();
        when(() => repo.move(any(), any())).thenAnswer((_) => reply.future);
        final typed = play.typeDoodle('قطة');
        expect(await play.sendDoodle('قطة'), BoardTap.ignored);
        reply.complete({
          'status': 'right',
          'points': 90,
          'word': {'ar': 'قطة', 'en': 'Cat'},
        });
        expect(await typed, BoardTap.right);
        expect(sent(), hasLength(1));
        expect(state().score, 90);
      });
    });

    testWidgets('a doodle passed with no connection is told to the server before the next name', (
      time,
    ) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        when(() => repo.move(any(), any())).thenThrow(StateError('offline'));
        await play.passDoodle();
        await time.pump(SoloBoardController.nameShown);
        expect(state().board.round, 1);
        clearInteractions(repo);

        // The server judges a name only for the doodle it is on itself.
        var at = 0;
        when(() => repo.move(any(), any())).thenAnswer((i) async {
          final move = i.positionalArguments[1] as Map<String, dynamic>;
          if (move['item'] != at) return {'status': 'late'};
          at++;
          final pass = move['pass'] == true;
          return {
            'status': pass ? 'passed' : 'right',
            'points': pass ? 0 : 70,
            'word': {'ar': 'سمكة', 'en': 'Fish'},
          };
        });
        expect(await play.sendDoodle('سمكة'), BoardTap.right);
        expect([for (final m in sent()) (m as Map<String, dynamic>)['item']], [0, 1]);
        expect(state().score, 70);
      });
    });

    testWidgets('an answer that settles nothing leaves the clock running', (time) async {
      await play(time, BoardKind.draw, dealt(), (play, state) async {
        answer({'status': 'late'});
        expect(await play.sendDoodle('قطة'), BoardTap.ignored);
        expect(state().named, isFalse);
        // Its time runs out all the same, and the next one comes.
        await time.pump(const Duration(seconds: 25));
        await time.pump(SoloBoardController.nameShown);
        expect(state().board.round, 1);
      });
    });
  });

  testWidgets('the round of a dare is the one it was made on, and ends like any other', (
    time,
  ) async {
    final dares = _Dares();
    when(() => dares.play('ABCD2345')).thenAnswer(
      (_) async => {'playId': 'p9', 'deals': _deals, 'limitMs': 60000, 'freezeMs': 2000},
    );
    final c = ProviderContainer(
      overrides: [
        boardsRepositoryProvider.overrideWithValue(repo),
        pictureCacheProvider.overrideWithValue(pictures),
        daresRepositoryProvider.overrideWithValue(dares),
      ],
    );
    final provider = soloBoardControllerProvider(BoardKind.quickEye, dareCode: 'ABCD2345');
    c.listen(provider, (_, _) {});
    await time.pump();
    await time.pump(SoloBoardController.count);
    expect(c.read(provider).board.cards, _deals.first);
    expect(c.read(provider.notifier).playId, 'p9');
    c.read(provider.notifier).tapPicture('🐈');
    await time.pump(const Duration(seconds: 61));
    await time.pump();
    verify(() => repo.finish('p9', taps: any(named: 'taps'))).called(1);
    verifyNever(() => repo.start(any()));
    c.dispose();
  });

  testWidgets('a game that cannot be dealt says so, and another try deals it', (time) async {
    when(() => repo.start(any())).thenThrow(Exception('down'));
    final c = ProviderContainer(overrides: [boardsRepositoryProvider.overrideWithValue(repo)]);
    final provider = soloBoardControllerProvider(BoardKind.quickEye);
    c.listen(provider, (_, _) {});
    await time.pump();
    expect(c.read(provider).stage, SoloStage.failed);
    when(() => repo.start(any())).thenAnswer((_) async => {'playId': 'p2', 'deals': _deals});
    await c.read(provider.notifier).retry();
    await time.pump();
    expect(c.read(provider).stage, SoloStage.ready);
    c.dispose();
  });
}
