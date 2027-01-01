import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_pin_views.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/play/renderers/globe_quiz_board.dart';
import 'package:lamma/features/play/renderers/paged_renderer.dart';
import 'package:lamma/features/play/renderers/pin_words.dart';
import 'package:lamma/features/play/renderers/place_photo.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_card.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/pump_screen.dart';

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _Request extends Fake implements PlayRequest;

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

GlobeData _globe(String slug) =>
    GlobeData.decode(File('assets/maps/globe/$slug.bin').readAsBytesSync().buffer.asByteData());

List<dynamic> _globeOverrides() => [
  globeDataProvider('world').overrideWith((ref) async => _globe('world')),
  globeShaderProvider.overrideWith((ref) async => null),
  globeTextureProvider(2048).overrideWith((ref) async => null),
  globeTextureProvider(1024).overrideWith((ref) async => null),
  mapAssetProvider('map-world')
      .overrideWith((ref) async => const MapAsset(id: 'map-world', slug: 'world')),
];

GlobePainter _painter(WidgetTester tester) =>
    tester
            .widget<CustomPaint>(
              find.descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint)).first,
            )
            .painter!
        as GlobePainter;

Offset _at(WidgetTester tester, double lat, double lng) {
  final paint = find
      .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
      .first;
  final rect = tester.getRect(paint);
  final (pos, depth) = GlobeProjection(
    camera: _painter(tester).controller.camera,
    size: rect.size,
  ).projectLatLng(lat, lng);
  expect(depth, greaterThan(0), reason: '$lat,$lng faces away');
  return rect.topLeft + pos;
}

Future<void> _pumpFor(WidgetTester tester, int frames, [int ms = 100]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

const _rules = <String, dynamic>{
  'timer': {'kind': 'perItem', 'seconds': 30},
  'tolerance': {'mapReachKm': 3000},
};

const _mode = Mode(id: 'mw', slug: 'where-is-it', name: 'فين ده؟', rules: _rules);

QuizDetail _detail() => QuizDetail(
  card: const QuizCard(
    id: 'pack',
    title: 'فين ده؟',
    lang: 'ar-EG',
    format: QuizFormat.map,
    tags: ['game:where-is-it'],
    itemCount: 150,
    drawCount: 2,
    publishedVersion: 1,
  ),
  doc: QuizDocument.fromJson({
    'version': 1,
    'format': 'MAP',
    'settings': {
      'defaultInput': 'point_map',
      'allowedInputs': ['point_map'],
    },
    'mapAssetId': 'map-world',
    'regions': <Object>[],
    'items': [
      for (final id in ['i1', 'i2'])
        {
          'id': id,
          'prompt': {'kind': 'image', 'mediaId': 'photo-$id', 'text': 'فين ده؟'},
          'input': {'kind': 'point_map'},
        },
    ],
  }),
  modes: const [_mode],
);

void main() {
  test("a place inside one country is judged by its own reach, not the globe's", () async {
    final l10n = await L10n.delegate.load(en);
    const egypt = ItemInput(kind: InputKind.pointMap, tolerance: ToleranceSpec(km: 400));
    const world = ItemInput(kind: InputKind.pointMap);
    expect(pinReachKm(world, 3000), 3000);
    expect(pinReachKm(egypt, 3000), 400);
    expect(pinReachKm(egypt, 300), 300, reason: "the mode's reach is the furthest there is");
    expect(pinReachKm(world, null), isNull);

    expect(pinVerdict(l10n, 200), l10n.pinVeryClose);
    expect(pinVerdict(l10n, 200, reach: 400), l10n.pinFar);
    expect(pinVerdict(l10n, 45, reach: 400), l10n.pinVeryClose);
    expect(pinVerdict(l10n, 500, reach: 400), l10n.pinVeryFar);
    expect(pinVerdict(l10n, 900), l10n.pinNotFar);
    expect(pinVerdict(l10n, null, reach: 400), l10n.timeUp);
  });

  setUpAll(() {
    registerFallbackValue(_Request());
    registerFallbackValue(const PointAnswer(0, 0));
  });

  group('alone', () {
    late _Repo repo;

    setUp(() {
      repo = _Repo();
      when(() => repo.submitPlay(any(), any())).thenAnswer(
        (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 2),
      );
    });

    for (final locale in [en, arEG]) {
      testWidgets('a pin is sent, the place is named with how far it was, and the player '
          'moves on ($locale)', (tester) async {
        when(
          () => repo.check(
            any(),
            itemId: any(named: 'itemId'),
            payload: any(named: 'payload'),
            modeId: any(named: 'modeId'),
            version: any(named: 'version'),
          ),
        ).thenAnswer(
          (_) async => CheckResult(
            isCorrect: true,
            closeness: 0.9,
            reveal: Reveal.fromJson(const {
              'point': {'lat': 29.98, 'lng': 31.13},
            }),
            explanation: 'The pyramids of Giza',
          ),
        );
        await pumpScreen(
          tester,
          const PlayScreen(quizId: 'pack', modeRef: 'where-is-it'),
          locale: locale,
          motion: MotionScale.off,
          overrides: [
            quizDetailProvider('pack').overrideWith((ref) async => _detail()),
            quizRepositoryProvider.overrideWithValue(repo),
            progressVersionProvider.overrideWith(_Version.new),
            soundEnabledProvider.overrideWith(_SoundOff.new),
            ..._globeOverrides(),
          ],
        );
        await _pumpFor(tester, 50);
        expect(find.byType(PlacePhoto), findsOneWidget);
        expect(find.byType(GlobeView), findsOneWidget);
        expect(find.byKey(AnswerPanel.nextKey), findsNothing);

        // Libya, a good way west of Giza.
        await tester.tapAt(_at(tester, 27, 20));
        await _pumpFor(tester, 3);
        final confirm = find.descendant(
          of: find.byType(GlobeQuizBoard),
          matching: find.byType(LammaButton),
        );
        await tester.tap(confirm.last);
        await _pumpFor(tester, 12);
        final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
        final session = playSessionProvider(const PlayArgs(quizId: 'pack', modeRef: 'where-is-it'));
        expect(container.read(session).answers['i1']?.payload, isA<PointAnswer>());
        // Nothing moves on by itself.
        await _pumpFor(tester, 30);
        expect(container.read(session).currentIndex, 0);
        expect(find.text('The pyramids of Giza'), findsOneWidget);
        expect(find.textContaining(locale == en ? 'km away' : 'على بعد'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(AnswerPanel.nextKey));
        await _pumpFor(tester, 5);
        expect(container.read(session).currentIndex, 1);
        expect(find.byKey(AnswerPanel.nextKey), findsNothing);

        // A pin put down and never sent is the answer when the time runs out.
        await tester.tapAt(_at(tester, 27, 20));
        await _pumpFor(tester, 3);
        expect(container.read(session).answers['i2'], isNull);
        container.read(session.notifier).onTimeUp();
        await _pumpFor(tester, 3);
        expect(container.read(session).answers['i2']?.payload, isA<PointAnswer>());
      });
    }
  });

  group('in a room', () {
    final item = MatchItem.fromJson(const {
      'itemIdx': 0,
      'timeLimitMs': 30000,
      'mapAssetId': 'map-world',
      'item': {
        'id': 'i1',
        'prompt': {'kind': 'image', 'mediaId': 'photo', 'text': 'فين ده؟'},
        'input': {'kind': 'point_map'},
      },
    });
    final state = LiveMatchState(
      me: 'u2',
      item: item,
      standings: const [
        Standing(userId: 'u1', name: 'Mona'),
        Standing(userId: 'u2', name: 'Omar'),
        Standing(userId: 'u3', name: 'Sara'),
      ],
      reveal: MatchReveal.fromJson(const {
        'itemIdx': 0,
        'correct': {
          'point': {'lat': 29.98, 'lng': 31.13},
        },
        'explanation': 'The pyramids of Giza',
        'perPlayer': [
          {
            'userId': 'u1',
            'points': 300,
            'isCorrect': true,
            'payload': {'lat': 10.0, 'lng': 20.0},
          },
          {'userId': 'u3', 'points': 0, 'isCorrect': false},
          {
            'userId': 'u2',
            'points': 1000,
            'isCorrect': true,
            'payload': {'lat': 30.0, 'lng': 31.2},
          },
        ],
      }),
    );

    test('the pins are listed from the nearest, and no pin comes last', () {
      expect(isPinItem(item), isTrue);
      final results = pinResultsOf(state);
      expect(results.map((r) => r.name), ['Omar', 'Mona', 'Sara']);
      expect(results.first.km, lessThan(25));
      expect(results.last.km, isNull);
    });

    testWidgets('the reveal shows every pin on the globe, and what each is worth', (tester) async {
      await pumpScreen(
        tester,
        SizedBox(
          height: 640,
          child: LivePinReveal(item: item, m: state, myId: 'u2'),
        ),
        overrides: _globeOverrides(),
      );
      await _pumpFor(tester, 12);
      final pins = _painter(tester).marks.pins;
      expect(pins.map((p) => p.label), ['1', '2']);
      expect(pins.map((p) => p.mine), [true, false]);
      expect(find.text('The pyramids of Giza'), findsOneWidget);
      expect(find.text('Right on the spot!'), findsOneWidget);
      expect(find.text('No pin'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the pin goes out as it is moved, and again when it is sent', (tester) async {
      final pending = <AnswerPayload?>[];
      AnswerPayload? sent;
      await pumpScreen(
        tester,
        SizedBox(
          height: 640,
          child: LivePinQuestion(
            item: item,
            m: state.copyWith(reveal: null),
            canAct: true,
            onAnswer: (p) async => sent = p,
            onPending: pending.add,
          ),
        ),
        overrides: _globeOverrides(),
      );
      await _pumpFor(tester, 5);
      await tester.tapAt(_at(tester, 20, 20));
      await _pumpFor(tester, 3);
      expect(pending.last, isA<PointAnswer>());
      expect(sent, isNull);
      await tester.tap(find.byType(LammaButton).last);
      await tester.pump();
      expect((sent! as PointAnswer).lat, closeTo(20, 0.6));
    });
  });

  test('how far is said in words and kilometres', () async {
    final l10n = await L10n.delegate.load(en);
    expect(pinDistanceLine(l10n, 1240.4), '1,240 km away');
    expect(pinDistanceLine(l10n, 3), 'Right on the spot!');
    expect(pinDistanceLine(l10n, null), 'No pin');
  });
}
