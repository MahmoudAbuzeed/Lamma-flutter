import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/play/renderers/flat_map_board.dart';
import 'package:lamma/features/play/renderers/globe_quiz_board.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/quiz_document.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fixtures.dart';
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

const _arabWorld = MapAsset(
  id: 'map-arab-world',
  slug: 'arab-world',
  nameAr: 'العالم العربي',
  nameEn: 'Arab world',
  regions: {
    'EG': {'nameAr': 'مصر', 'nameEn': 'Egypt'},
    'SA': {'nameAr': 'السعودية', 'nameEn': 'Saudi Arabia'},
  },
);

/// Globe files from disk, no shader, no texture: the vector path, like a device
/// whose shader failed to compile.
List<dynamic> _globeOverrides() => [
  globeDataProvider('world').overrideWith((ref) async => _globe('world')),
  globeShaderProvider.overrideWith((ref) async => null),
  globeTextureProvider(2048).overrideWith((ref) async => null),
  globeTextureProvider(1024).overrideWith((ref) async => null),
  mapAssetProvider('map-arab-world').overrideWith((ref) async => _arabWorld),
  mapAssetProvider('map-world')
      .overrideWith((ref) async => const MapAsset(id: 'map-world', slug: 'world')),
];

/// Where a latitude/longitude sits on screen for the globe being shown.
Offset _screenPointOf(WidgetTester tester, double lat, double lng) {
  final paint = find
      .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
      .first;
  final painter = tester.widget<CustomPaint>(paint).painter! as GlobePainter;
  final rect = tester.getRect(paint);
  final (pos, depth) = GlobeProjection(
    camera: painter.controller.camera,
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

void main() {
  setUpAll(() => registerFallbackValue(_Request()));

  for (final (locale, motion) in [(en, MotionScale.off), (arEG, MotionScale.full)]) {
    testWidgets(
      'map-1 on the globe (${locale.languageCode}, ${motion.name}): tapping Egypt answers',
      (tester) async {
        final detail = fixtureDetail('map-1');
        final repo = _Repo();
        when(() => repo.submitPlay(any(), any())).thenAnswer(
          (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
        );
        await pumpScreen(
          tester,
          PlayScreen(quizId: detail.id, modeRef: 'classic'),
          locale: locale,
          motion: motion,
          overrides: [
            quizDetailProvider(detail.id).overrideWith((ref) async => detail),
            quizRepositoryProvider.overrideWithValue(repo),
            progressVersionProvider.overrideWith(_Version.new),
            soundEnabledProvider.overrideWith(_SoundOff.new),
            revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
            ..._globeOverrides(),
          ],
        );
        await _pumpFor(tester, 40);
        expect(find.byType(GlobeView), findsOneWidget);
        expect(find.byType(FlatMapBoard), findsNothing);

        await tester.tapAt(_screenPointOf(tester, 27, 30));
        await _pumpFor(tester, 3);
        final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
        final s = container.read(
          playSessionProvider(PlayArgs(quizId: detail.id, modeRef: 'classic')),
        );
        final a = s.answers['m0'];
        expect(a?.payload, isA<RegionAnswer>().having((p) => p.regionId, 'regionId', 'EG'));
        expect(a?.correct, isTrue);
        expect(find.textContaining(locale == en ? 'Egypt' : 'مصر'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('a wrong tap shows the right country through the hold, then frees it', (
    tester,
  ) async {
    final detail = fixtureDetail('map-1');
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      locale: arEG,
      motion: MotionScale.off,
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
        ..._globeOverrides(),
      ],
    );
    await _pumpFor(tester, 40);
    GlobeMarks marks() {
      final paint = find
          .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
          .first;
      return (tester.widget<CustomPaint>(paint).painter! as GlobePainter).marks;
    }

    final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
    final session = playSessionProvider(PlayArgs(quizId: detail.id, modeRef: 'classic'));
    expect(marks().answered, isEmpty);

    // Saudi Arabia for "مصر": wrong. The tap shows rose, Egypt green, and the prompt stays.
    await tester.tapAt(_screenPointOf(tester, 24, 45));
    await tester.pump();
    expect(marks().answered, {'SA': false, 'EG': true});
    expect(find.textContaining('مصر'), findsWidgets);
    // Nothing answers during the hold.
    await tester.tapAt(_screenPointOf(tester, 32, -6));
    await tester.pump();
    expect(container.read(session).answers.length, 1);

    // After the hold the next prompt is up and Saudi Arabia is free for it.
    await _pumpFor(tester, 8);
    expect(marks().answered, isEmpty);
    expect(find.textContaining('السعودية'), findsWidgets);
    await tester.tapAt(_screenPointOf(tester, 24, 45));
    await tester.pump();
    expect(marks().answered, {'SA': true});
    expect(container.read(session).answers['m1']?.correct, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on a country outside the quiz answers wrong and shows rose', (tester) async {
    final detail = fixtureDetail('map-1');
    final repo = _Repo();
    when(() => repo.submitPlay(any(), any())).thenAnswer(
      (_) async => const PlayResult(playId: 'p1', score: 1, maxScore: 1, correct: 1, total: 1),
    );
    await pumpScreen(
      tester,
      PlayScreen(quizId: detail.id, modeRef: 'classic'),
      locale: arEG,
      motion: MotionScale.off,
      overrides: [
        quizDetailProvider(detail.id).overrideWith((ref) async => detail),
        quizRepositoryProvider.overrideWithValue(repo),
        progressVersionProvider.overrideWith(_Version.new),
        soundEnabledProvider.overrideWith(_SoundOff.new),
        revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
        ..._globeOverrides(),
      ],
    );
    await _pumpFor(tester, 40);
    final paint = find
        .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
        .first;

    // Libya for "مصر": not one of the quiz's regions, still a wrong answer.
    await tester.tapAt(_screenPointOf(tester, 27, 18));
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(PlayScreen)));
    final a = container
        .read(playSessionProvider(PlayArgs(quizId: detail.id, modeRef: 'classic')))
        .answers['m0'];
    expect(a?.payload, isA<RegionAnswer>().having((p) => p.regionId, 'regionId', 'LY'));
    expect(a?.correct, isFalse);
    expect((tester.widget<CustomPaint>(paint).painter! as GlobePainter).marks.answered, {
      'LY': false,
      'EG': true,
    });
    await _pumpFor(tester, 8);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirm tap mode selects first, then the button answers', (tester) async {
    String? answered;
    await pumpScreen(
      tester,
      SizedBox(
        height: 520,
        child: GlobeQuizBoard(
          mapAssetId: 'map-arab-world',
          regions: const [
            Region(id: 'EG', svgId: 'EG'),
            Region(id: 'SA', svgId: 'SA'),
          ],
          tapMode: GlobeTapMode.confirm,
          onRegionTap: (id) => answered = id,
          fallback: (_) => const Text('flat'),
        ),
      ),
      overrides: _globeOverrides(),
    );
    await settle(tester);
    await tester.tapAt(_screenPointOf(tester, 27, 30));
    await _pumpFor(tester, 3);
    expect(answered, isNull);
    expect(find.textContaining('Egypt'), findsOneWidget);
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(answered, 'EG');
  });

  testWidgets('point mode drops a pin, moves it, and confirms it', (tester) async {
    (double, double)? got;
    await pumpScreen(
      tester,
      SizedBox(
        height: 520,
        child: GlobeQuizBoard(
          mapAssetId: 'map-world',
          regions: const [],
          pointMode: true,
          onConfirmPoint: (lat, lng) => got = (lat, lng),
          fallback: (_) => const Text('flat'),
        ),
      ),
      overrides: _globeOverrides(),
    );
    await settle(tester);
    expect(find.text('Tap the globe to drop the pin'), findsOneWidget);
    await tester.tapAt(_screenPointOf(tester, 10, 10));
    await _pumpFor(tester, 3);
    expect(find.text('Tap again to move the pin, then confirm'), findsOneWidget);
    await tester.tapAt(_screenPointOf(tester, 20, 20));
    await _pumpFor(tester, 3);
    await tester.tap(find.text('Confirm'));
    await tester.pump();
    expect(got, isNotNull);
    expect(got!.$1, closeTo(20, 0.5));
    expect(got!.$2, closeTo(20, 0.5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('falls back to the flat board when a region has no polygon', (tester) async {
    await pumpScreen(
      tester,
      SizedBox(
        height: 520,
        child: GlobeQuizBoard(
          mapAssetId: 'map-mars',
          regions: const [Region(id: 'OLY', svgId: 'OLY')],
          fallback: (_) => const Text('flat'),
        ),
      ),
      overrides: [
        ..._globeOverrides(),
        mapAssetProvider('map-mars').overrideWith((ref) async => throw StateError('offline')),
      ],
    );
    await settle(tester);
    expect(find.text('flat'), findsOneWidget);
    expect(find.byType(GlobeView), findsNothing);
  });
}
