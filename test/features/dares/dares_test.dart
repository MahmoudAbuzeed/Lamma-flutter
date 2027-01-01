import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/features/dares/data/dares_repository.dart';
import 'package:lamma/features/dares/domain/dare.dart';
import 'package:lamma/features/dares/presentation/dare_screen.dart';
import 'package:lamma/features/dares/presentation/dare_widgets.dart';
import 'package:lamma/features/dares/presentation/dares_screen.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/features/games/presentation/game_steps.dart';
import 'package:lamma/features/share/presentation/result_card.dart';
import 'package:lamma/features/share/presentation/share_result.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Dares extends Mock implements DaresRepository;

/// What the server answers for a dare of Omar's on a quiz, with [more] over it.
Dare _dare([Map<String, dynamic> more = const {}]) => Dare.fromJson({
  'code': 'ABCD2345',
  'link': 'https://l/d/ABCD2345',
  'from': {'id': 'u2', 'name': 'Omar', 'avatarUrl': null},
  'mine': false,
  'quiz': {'id': 'q1', 'title': 'Capitals', 'lang': 'ar-EG', 'format': 'MULTIPLE_CHOICE'},
  'game': null,
  'mode': {'id': 'mode1', 'slug': 'classic', 'name': 'Classic'},
  'difficulty': 'HARD',
  'score': 940,
  'correct': 7,
  'total': 10,
  'ms': 41000,
  'createdAt': DateTime.now().toUtc().toIso8601String(),
  'expiresAt': DateTime.now().toUtc().add(const Duration(hours: 5)).toIso8601String(),
  'over': false,
  'myAnswer': null,
  'answers': const <dynamic>[],
  ...more,
});

Map<String, dynamic> _answer(String id, String name, int score, String outcome) => {
  'user': {'id': id, 'name': name, 'avatarUrl': null},
  'score': score,
  'correct': 8,
  'total': 10,
  'ms': 1000,
  'outcome': outcome,
  'at': DateTime.now().toUtc().toIso8601String(),
};

const _onBoard = {
  'quiz': null,
  'mode': null,
  'game': 'quick-eye',
  'score': 14,
  'correct': 14,
  'total': 15,
};

void main() {
  Future<NavLog> open(WidgetTester tester, Dare dare, {Locale locale = en, bool guest = false}) =>
      pumpScreen(
        tester,
        const DareScreen(code: 'ABCD2345'),
        locale: locale,
        auth: guest ? guestAuth() : null,
        overrides: [dareProvider('ABCD2345').overrideWith((ref) async => dare)],
      );

  group('what the server says', () {
    test('a dare is played once, by someone else, while it is open', () {
      expect(_dare().canPlay, isTrue);
      expect(_dare({'mine': true}).canPlay, isFalse);
      expect(_dare({'over': true}).canPlay, isFalse);
      expect(_dare({'quiz': null}).canPlay, isFalse);
      expect(
        _dare({
          'myAnswer': {'score': 1, 'outcome': 'kept'},
        }).canPlay,
        isFalse,
      );
    });

    test('a game is known by its key, or by the tag of its pack', () {
      expect(_dare(_onBoard).game, GameKey.quickEye);
      expect(_dare().game, isNull);
      final pack = _dare({
        'quiz': {
          'id': 'q2',
          'title': 'x',
          'lang': 'ar-EG',
          'format': 'MAP',
          'tags': ['game:where-is-it'],
        },
      });
      expect(pack.game, GameKey.whereIsIt);
      expect(pack.canPlay, isTrue);
    });

    test('a game of a newer app is not one this build can start', () {
      final d = _dare({..._onBoard, 'game': 'chess'});
      expect((d.unknownGame, d.canPlay), (true, false));
    });
  });

  group('behind the link', () {
    testWidgets('says whose score it is, how it goes, and plays the very same round', (
      tester,
    ) async {
      final nav = await open(tester, _dare());
      expect(find.text('Omar dares you'), findsOneWidget);
      expect(find.text('Capitals'), findsOneWidget);
      expect(find.text('940'), findsOneWidget);
      expect(find.text('7 of 10 right'), findsOneWidget);
      expect(find.byType(StepsCard), findsOneWidget);
      expect(find.byType(DareSides), findsNothing);
      await tester.tap(find.byKey(const ValueKey('play-dare')));
      await settle(tester);
      final to = Uri.parse(nav.single);
      expect(to.path, '/quiz/q1/play');
      expect(to.queryParameters, containsPair('mode', 'mode1'));
      expect(to.queryParameters, containsPair('difficulty', 'HARD'));
      expect(to.queryParameters, containsPair('dare', 'ABCD2345'));
    });

    testWidgets('a game with no quiz explains itself and opens as itself', (tester) async {
      final nav = await open(tester, _dare(_onBoard));
      expect(find.text('Quick Eye'), findsWidgets);
      expect(tester.widget<GameSteps>(find.byType(GameSteps)).game, GameKey.quickEye);
      await tester.tap(find.byKey(const ValueKey('play-dare')));
      await settle(tester);
      expect(nav.single, Routes.gamePlay('quick-eye', dare: 'ABCD2345'));
    });

    for (final (outcome, score, line) in [
      ('beaten', 990, 'You beat Omar'),
      ('kept', 300, 'Omar is still ahead'),
      ('tied', 940, 'A tie'),
    ]) {
      testWidgets('played: both scores, and who is ahead ($outcome)', (tester) async {
        await open(
          tester,
          _dare({
            'myAnswer': {'score': score, 'correct': 8, 'total': 10, 'outcome': outcome},
            'answers': [_answer('u1', 'Mona', score, outcome)],
          }),
        );
        expect(find.text(line), findsOneWidget);
        expect(find.byKey(const ValueKey('play-dare')), findsNothing);
        expect(find.text('Who played'), findsOneWidget);
        expect(find.widgetWithText(LammaButton, 'Play a round of your own'), findsOneWidget);
        expectNoEmojiText(tester);
      });
    }

    testWidgets('its sender sees who played, and can send it again', (tester) async {
      await open(
        tester,
        _dare({
          'mine': true,
          'answers': [_answer('u3', 'Sara', 990, 'beaten'), _answer('u4', 'Ali', 100, 'kept')],
        }),
      );
      expect(find.text('Your dare'), findsOneWidget);
      expect(find.text('Sara'), findsOneWidget);
      expect(find.text('Ali'), findsOneWidget);
      expect(find.byKey(const ValueKey('play-dare')), findsNothing);
      expect(find.widgetWithText(LammaButton, 'Send a dare'), findsOneWidget);
    });

    testWidgets('over: nothing to play but a round of one’s own', (tester) async {
      final nav = await open(tester, _dare({'over': true}));
      expect(find.text('This dare has run out.'), findsOneWidget);
      expect(find.byKey(const ValueKey('play-dare')), findsNothing);
      await tester.tap(find.widgetWithText(LammaButton, 'Play a round of your own'));
      await settle(tester);
      expect(nav.single, Routes.quiz('q1'));
    });

    testWidgets('a game this build does not know asks for the newer app', (tester) async {
      await open(tester, _dare({..._onBoard, 'game': 'chess'}));
      expect(find.text('This game needs the latest version of Lamma.'), findsOneWidget);
      expect(find.byKey(const ValueKey('play-dare')), findsNothing);
    });

    testWidgets('a link with no dare behind it says so', (tester) async {
      await pumpScreen(
        tester,
        const DareScreen(code: 'ABCD2345'),
        overrides: [
          dareProvider('ABCD2345').overrideWith(
            (ref) async => throw ApiHttpError(
              ErrorEnvelope.fromJson(const {
                'code': 'DARE_NOT_FOUND',
                'message': 'This dare was not found.',
              }, fallbackStatus: 404),
            ),
          ),
        ],
      );
      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('This dare was not found.'), findsOneWidget);
    });

    testWidgets('fits in Egyptian Arabic', (tester) async {
      await open(tester, _dare(), locale: arEG);
      expect(find.text('Omar بيتحداك'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expectNoEmojiText(tester);
    });
  });

  group('sending one', () {
    late _Dares repo;
    setUp(() {
      repo = _Dares();
      when(() => repo.mine()).thenAnswer((_) async => const []);
      when(() => repo.create(any(), board: any(named: 'board'))).thenAnswer(
        (_) async => SentDare(
          code: 'ABCD2345',
          link: 'https://l/d/ABCD2345',
          expiresAt: DateTime.now().add(const Duration(hours: 24)),
        ),
      );
    });

    Future<void> result(WidgetTester tester, {bool canDare = true, bool on = true}) => pumpScreen(
      tester,
      Scaffold(
        body: SendRound(
          playId: 'p1',
          board: true,
          canDare: canDare,
          share: () => const BoardShare(title: 'Quick Eye', emoji: '👀', score: 9, line: 'x'),
        ),
      ),
      overrides: [
        daresRepositoryProvider.overrideWithValue(repo),
        flagProvider(FlagKeys.scoreDares).overrideWithValue(on),
      ],
    );

    testWidgets('makes the dare, and the picture goes out with its link', (tester) async {
      await result(tester);
      expect(find.text('Who can beat you?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('send-dare')));
      await settle(tester);
      verify(() => repo.create('p1', board: true)).called(1);
      expect(find.widgetWithText(LammaButton, 'Send a dare'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a round the server will not take, or the switch off, leaves the picture', (
      tester,
    ) async {
      await result(tester, canDare: false);
      expect(find.byType(SendDareCard), findsNothing);
      expect(find.byType(ShareResultButton), findsOneWidget);
      await result(tester, on: false);
      expect(find.byType(SendDareCard), findsNothing);
      expect(find.byType(ShareResultButton), findsOneWidget);
    });
  });

  group('the week’s', () {
    Future<NavLog> home(WidgetTester tester, Widget screen, List<Dare> dares) =>
        pumpScreen(tester, screen, overrides: [myDaresProvider.overrideWith((ref) async => dares)]);

    testWidgets('Home has no row before there is one', (tester) async {
      await home(tester, const Scaffold(body: DaresCard()), const []);
      expect(find.byKey(const ValueKey('dares-entry')), findsNothing);
    });

    testWidgets('Home counts who answered mine, and opens the list', (tester) async {
      final nav = await home(tester, const Scaffold(body: DaresCard()), [
        _dare({
          'mine': true,
          'answers': [_answer('u3', 'Sara', 1, 'kept'), _answer('u4', 'Ali', 2, 'kept')],
        }),
      ]);
      expect(find.text('2 people played'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dares-entry')));
      await settle(tester);
      expect(nav.single, Routes.dares);
    });

    testWidgets('the list says how each one went', (tester) async {
      final nav = await home(tester, const DaresScreen(), [
        _dare({
          'code': 'AAAAAAAA',
          'mine': true,
          'answers': [_answer('u3', 'Sara', 1, 'kept')],
        }),
        _dare({
          'code': 'BBBBBBBB',
          ..._onBoard,
          'myAnswer': {'score': 20, 'outcome': 'beaten'},
        }),
      ]);
      expect(find.text('1 person played'), findsOneWidget);
      expect(find.text('You beat Omar'), findsOneWidget);
      // My own score on someone else's dare.
      expect(find.text('20'), findsOneWidget);
      await tester.tap(find.text('You beat Omar'));
      await settle(tester);
      expect(nav.single, '/d/BBBBBBBB');
    });
  });

  test('the switch is off until the server says otherwise', () {
    expect(FeatureFlags.defaultOff, containsAll([FlagKeys.scoreDares, FlagKeys.roomEvening]));
  });
}
