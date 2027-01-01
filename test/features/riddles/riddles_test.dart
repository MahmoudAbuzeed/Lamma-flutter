import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/app_mode/app_mode_controller.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/network/api_exception.dart';
import 'package:lamma/core/network/error_envelope.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/play/prompts/covered_picture.dart';
import 'package:lamma/features/play/renderers/globe_quiz_board.dart';
import 'package:lamma/features/riddles/data/riddles_repository.dart';
import 'package:lamma/features/riddles/domain/riddles.dart';
import 'package:lamma/features/riddles/presentation/riddle_night_screen.dart';
import 'package:lamma/features/riddles/presentation/riddles_card.dart';
import 'package:lamma/features/riddles/presentation/riddles_screen.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/share/presentation/result_card.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Riddles extends Mock implements RiddlesRepository;

const _locked = ApiHttpError(
  ErrorEnvelope(statusCode: 404, code: 'RIDDLE_LOCKED', message: 'Not open yet'),
);

/// The answer of `GET /riddles` on night [tonight]; [answers] is night → points.
RiddleMonth _month({int tonight = 3, bool finished = false, Map<int, int> answers = const {}}) {
  final now = DateTime.now().toUtc();
  return RiddleMonth.fromJson({
    'season': {
      'slug': 'ramadan-1448',
      'title': 'فوازير لمّة',
      'lang': 'ar-EG',
      'nights': 30,
      'tonight': tonight,
      'finished': finished,
      'firstOpensAt': now.add(const Duration(days: 3)).toIso8601String(),
      'nextOpensAt': finished ? null : now.add(const Duration(hours: 5)).toIso8601String(),
      'maxPoints': 100,
      'serverNow': now.millisecondsSinceEpoch,
    },
    'nights': [
      for (var n = 1; n <= 30; n++)
        {
          'night': n,
          'state': finished || n < tonight
              ? 'late'
              : n == tonight
              ? 'open'
              : 'locked',
          'kind': finished || n <= tonight ? 'verse' : null,
          'answer': answers.containsKey(n)
              ? {'isCorrect': answers[n]! > 0, 'points': answers[n], 'late': false}
              : null,
        },
    ],
    'me': {
      'points': answers.values.fold<int>(0, (a, b) => a + b),
      'solved': answers.values.where((p) => p > 0).length,
    },
  });
}

Map<String, dynamic> _doc(Map<String, dynamic> item, {String format = 'MULTIPLE_CHOICE'}) => {
  'version': 1,
  'format': format,
  'settings': {
    'defaultInput': format == 'MAP' ? 'point_map' : 'mcq',
    'allowedInputs': [if (format == 'MAP') 'point_map' else 'mcq'],
  },
  if (format == 'MAP') 'mapAssetId': 'map-world',
  'items': [item],
};

const _choices = {
  'kind': 'mcq',
  'options': [
    {'id': 'a', 'text': 'الفانوس'},
    {'id': 'b', 'text': 'الشمعة'},
    {'id': 'c', 'text': 'النجفة'},
    {'id': 'd', 'text': 'الكشاف'},
  ],
};

final _verse = Riddle.fromJson({
  'night': 3,
  'kind': 'verse',
  'lang': 'ar-EG',
  'late': false,
  'doc': _doc({
    'id': 'n3',
    'prompt': {'kind': 'text', 'text': 'قزازي ملوّن\nوقلبي منوّر'},
    'input': _choices,
  }),
  'preload': <dynamic>[],
  'answer': null,
});

final _hidden = Riddle.fromJson({
  'night': 2,
  'kind': 'hidden',
  'late': true,
  'doc': _doc({
    'id': 'n2',
    'prompt': {'kind': 'image', 'mediaId': 'p1'},
    'input': _choices,
  }),
  'preload': <dynamic>[
    {'id': 'p1', 'kind': 'image', 'attribution': 'Someone, CC BY 4.0'},
  ],
});

final _where = Riddle.fromJson({
  'night': 3,
  'kind': 'where',
  'doc': _doc({
    'id': 'n3',
    'prompt': {'kind': 'image', 'mediaId': 'p1'},
    'input': {'kind': 'point_map'},
  }, format: 'MAP'),
  'preload': <dynamic>[
    {'id': 'p1', 'kind': 'image'},
  ],
});

final _right = RiddleResult.fromJson({
  'payload': {'optionId': 'a'},
  'isCorrect': true,
  'points': 100,
  'late': false,
  'reveal': {'optionId': 'a'},
  'answer': 'الفانوس',
  'emoji': '🏮',
  'fact': 'حكاية الفانوس',
});

List<RiddleRow> _rows(List<(String, String, int)> rows) => [
  for (final (i, r) in rows.indexed)
    RiddleRow(
      user: RiddlePlayer(id: r.$1, name: r.$2),
      points: r.$3,
      solved: r.$3 ~/ 100,
      rank: i + 1,
    ),
];

void main() {
  late _Riddles riddles;

  setUp(() {
    riddles = _Riddles();
    when(() => riddles.month()).thenAnswer((_) async => _month());
    when(() => riddles.table(roomId: any(named: 'roomId')))
        .thenAnswer((_) async => _rows([('u1', 'Mona Adel', 0)]));
    when(() => riddles.night(any())).thenAnswer((_) async => _verse);
    when(() => riddles.answer(any(), any(), latencyMs: any(named: 'latencyMs')))
        .thenAnswer((_) async => _right);
  });

  List<dynamic> overrides({bool on = true, List<RoomSummary> rooms = const []}) => [
    riddlesRepositoryProvider.overrideWithValue(riddles),
    effectiveAppModeProvider.overrideWithValue(AppMode.solo),
    flagProvider(FlagKeys.ramadanNights).overrideWithValue(on),
    flagProvider(FlagKeys.rooms).overrideWithValue(true),
    myRoomsProvider.overrideWith((_) async => rooms),
  ];

  Future<L10n> l10n() => L10n.delegate.load(en);

  test('the month is off until the server says on', () {
    expect(FeatureFlags.defaultOff, contains(FlagKeys.ramadanNights));
    expect(FeatureFlags.empty.isOn(FlagKeys.ramadanNights), isFalse);
  });

  test('a countdown runs on the phone’s clock, however wrong it is', () {
    final next = DateTime.utc(2027, 2, 9, 17);
    final month = _month().copyWith(skew: const Duration(minutes: 7));
    expect(month.onThisPhone(next), DateTime.utc(2027, 2, 9, 17, 7));
  });

  test('a state or a kind from a later server does not break the month', () {
    final n = RiddleNight.fromJson({'night': 1, 'state': 'bonus', 'kind': 'song'});
    expect(n.isOpen, isFalse);
    expect(n.kind, RiddleKind.unknown);
  });

  group('the card on Home', () {
    Future<void> shows(WidgetTester tester, RiddleMonth month, String line) async {
      when(() => riddles.month()).thenAnswer((_) async => month);
      await pumpScreen(tester, const RiddlesCard(), overrides: overrides());
      expect(find.text(line), findsOneWidget);
    }

    testWidgets('counts the days before the first night', (tester) async {
      await shows(tester, _month(tonight: 0), (await l10n()).riddlesCardSoon(3));
    });
    testWidgets('says tonight’s riddle is waiting', (tester) async {
      await shows(tester, _month(), (await l10n()).riddlesCardTonight(3));
    });
    testWidgets('and that it is done', (tester) async {
      await shows(tester, _month(answers: {3: 100}), (await l10n()).riddlesCardDone);
    });
    testWidgets('and that the month is over', (tester) async {
      await shows(tester, _month(tonight: 0, finished: true), (await l10n()).riddlesCardOver);
    });

    testWidgets('opens the month', (tester) async {
      final nav = await pumpScreen(tester, const RiddlesCard(), overrides: overrides());
      await tester.tap(find.byKey(const ValueKey('riddles-entry')));
      await settle(tester);
      expect(nav, [Routes.riddles]);
    });

    testWidgets('is not there, and asks nothing, while the switch is off', (tester) async {
      await pumpScreen(tester, const RiddlesCard(), overrides: overrides(on: false));
      expect(find.byType(FeatureCard), findsNothing);
      verifyNever(() => riddles.month());
    });

    testWidgets('is not there with no season, or a server that has none', (tester) async {
      when(() => riddles.month()).thenAnswer((_) async => const RiddleMonth());
      await pumpScreen(tester, const RiddlesCard(), overrides: overrides());
      expect(find.byType(FeatureCard), findsNothing);
      when(() => riddles.month()).thenThrow(_locked);
      await pumpScreen(tester, const RiddlesCard(key: ValueKey('b')), overrides: overrides());
      expect(find.byType(FeatureCard), findsNothing);
    });
  });

  group('the month', () {
    testWidgets('leads with tonight, and its button opens it', (tester) async {
      final nav = await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      expect(find.text((await l10n()).riddlesNightOf(3, 30)), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('riddles-tonight')));
      await settle(tester);
      expect(nav, [Routes.riddle(3)]);
      expectNoEmojiText(tester);
    });

    testWidgets('opens a night that was missed, and not one to come', (tester) async {
      final nav = await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      expect(find.byIcon(LammaIcons.lock), findsNWidgets(27));
      await pick(tester, find.byKey(const ValueKey('lantern-4')));
      expect(nav, isEmpty);
      expect(find.text((await l10n()).riddlesLocked), findsOneWidget);
      await pick(tester, find.byKey(const ValueKey('lantern-1')));
      expect(nav, [Routes.riddle(1)]);
    });

    testWidgets('after tonight’s answer it counts down to the next', (tester) async {
      when(() => riddles.month()).thenAnswer((_) async => _month(answers: {2: 100, 3: 0}));
      await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      final l = await l10n();
      expect(find.byKey(const ValueKey('riddles-tonight')), findsNothing);
      expect(find.text(l.riddlesGotNone), findsOneWidget);
      expect(find.text(l.riddlesNextIn), findsOneWidget);
      expect(find.text(l.riddlesMine(100, 1, 30)), findsOneWidget);
    });

    testWidgets('alone at the table, a player is told how to get company', (tester) async {
      final nav = await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      await pick(tester, find.text((await l10n()).riddlesAddFriends));
      expect(nav, [Routes.friends]);
    });

    testWidgets('a pinned room has a table of its own', (tester) async {
      when(() => riddles.table(roomId: 'family'))
          .thenAnswer((_) async => _rows([('u2', 'Teta', 300), ('u1', 'Mona Adel', 100)]));
      await pumpScreen(
        tester,
        const RiddlesScreen(),
        overrides: overrides(
          rooms: const [
            RoomSummary(id: 'family', code: '111111', title: 'The family', ownerUserId: 'u2'),
            RoomSummary(id: 'once', code: '222222', title: 'Just tonight'),
          ],
        ),
      );
      expect(find.text('Just tonight'), findsNothing);
      await pick(tester, find.byKey(const ValueKey('table-family')));
      expect(find.text('Teta'), findsOneWidget);
      expect(find.text('300'), findsOneWidget);
    });

    testWidgets('before the first night there is no table and nothing to share', (tester) async {
      when(() => riddles.month()).thenAnswer((_) async => _month(tonight: 0));
      await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      expect(find.text((await l10n()).riddlesFirstIn), findsOneWidget);
      expect(find.byKey(const ValueKey('riddles-share')), findsNothing);
      verifyNever(() => riddles.table(roomId: any(named: 'roomId')));
    });

    testWidgets('the picture to send carries the lit lanterns and no name', (tester) async {
      when(() => riddles.month()).thenAnswer((_) async => _month(answers: {1: 50, 2: 100}));
      await pumpScreen(tester, const RiddlesScreen(), overrides: overrides());
      await pick(tester, find.byKey(const ValueKey('riddles-share')));
      final share = tester.widget<ResultCard>(find.byType(ResultCard)).share as RiddlesShare;
      expect((share.points, share.solved), (150, 2));
      expect(share.nights, hasLength(30));
      expect(share.nights.where((lit) => lit), hasLength(2));
      expect(
        find.descendant(of: find.byType(ResultCard), matching: find.text('Mona Adel')),
        findsNothing,
      );
    });
  });

  group('a night', () {
    testWidgets('takes one answer, then tells the story', (tester) async {
      await pumpScreen(tester, const RiddleNightScreen(night: 3), overrides: overrides());
      expect(find.text('حكاية الفانوس'), findsNothing);
      await pick(tester, find.text('الفانوس'));
      verify(() => riddles.answer(3, {'optionId': 'a'})).called(1);
      final l = await l10n();
      expect(find.text(l.answerRight), findsOneWidget);
      expect(find.text(l.riddlesPoints(100)), findsOneWidget);
      expect(find.text('حكاية الفانوس'), findsOneWidget);
      await pick(tester, find.text('الشمعة'));
      verifyNever(() => riddles.answer(3, {'optionId': 'b'}));
      expectNoEmojiText(tester);
    });

    testWidgets('a lost connection uses nothing up', (tester) async {
      when(() => riddles.answer(any(), any(), latencyMs: any(named: 'latencyMs')))
          .thenThrow(const ApiNetworkError());
      await pumpScreen(tester, const RiddleNightScreen(night: 3), overrides: overrides());
      await pick(tester, find.text('الشمعة'));
      expect(find.byKey(const ValueKey('riddle-back')), findsNothing);
      when(() => riddles.answer(any(), any(), latencyMs: any(named: 'latencyMs')))
          .thenAnswer((_) async => _right);
      await pick(tester, find.text('الفانوس'));
      expect(find.byKey(const ValueKey('riddle-back')), findsOneWidget);
    });

    testWidgets('already answered, it opens on how it went', (tester) async {
      when(() => riddles.night(3)).thenAnswer((_) async => _verse.copyWith(answer: _right));
      await pumpScreen(tester, const RiddleNightScreen(night: 3), overrides: overrides());
      expect(find.text('حكاية الفانوس'), findsOneWidget);
      await pick(tester, find.text('الشمعة'));
      verifyNever(() => riddles.answer(any(), any(), latencyMs: any(named: 'latencyMs')));
    });

    testWidgets('a hidden picture stays covered until the answer', (tester) async {
      when(() => riddles.night(2)).thenAnswer((_) async => _hidden);
      await pumpScreen(tester, const RiddleNightScreen(night: 2), overrides: overrides());
      CoveredPicture picture() => tester.widget<CoveredPicture>(find.byType(CoveredPicture));
      expect(picture().uncovered, isFalse);
      // The credit could name what is in the picture.
      expect(picture().credit, isNull);
      expect(find.textContaining((await l10n()).riddlesLate), findsOneWidget);
      await pick(tester, find.text('الفانوس'));
      expect(picture().uncovered, isTrue);
      expect(picture().credit, 'Someone, CC BY 4.0');
    });

    testWidgets('a place is answered with a pin, and shows how far it was', (tester) async {
      when(() => riddles.night(3)).thenAnswer((_) async => _where);
      when(() => riddles.answer(any(), any(), latencyMs: any(named: 'latencyMs'))).thenAnswer(
        (_) async => RiddleResult.fromJson({
          'payload': {'lat': 31.0, 'lng': 31.2},
          'isCorrect': false,
          'points': 92,
          'reveal': {
            'point': {'lat': 30.0287, 'lng': 31.2495},
          },
          'answer': 'جامع أحمد بن طولون',
        }),
      );
      await pumpScreen(tester, const RiddleNightScreen(night: 3), overrides: overrides());
      GlobeQuizBoard globe() => tester.widget<GlobeQuizBoard>(find.byType(GlobeQuizBoard));
      expect(globe().revealPoint, isNull);
      globe().onConfirmPoint!(31, 31.2);
      await settle(tester);
      verify(() => riddles.answer(3, {'lat': 31.0, 'lng': 31.2})).called(1);
      expect(globe().revealPoint, isNotNull);
      final l = await l10n();
      expect(find.text(l.riddlesAnswerIs('جامع أحمد بن طولون')), findsOneWidget);
      expect(find.text(l.pinKmAway('108')), findsOneWidget);
      expect(find.text(l.answerWrong), findsNothing);
    });

    testWidgets('a night that is not open yet says so', (tester) async {
      when(() => riddles.night(9)).thenThrow(_locked);
      await pumpScreen(tester, const RiddleNightScreen(night: 9), overrides: overrides());
      expect(find.text('Not open yet'), findsOneWidget);
    });
  });

  test('every picture the first month’s answers bring is in the app', () {
    for (final e in '🏮 💥 🥟 🌴 🥁 🍯 👤 🖊️ 🪞 🌕 🐝 🌊 🪡 🫘 🕰️ 🧅 🗣️ 📖 🍪 🎁'.split(' ')) {
      expect(EmojiText.hasArtIn(e), isTrue, reason: e);
    }
  });
}
