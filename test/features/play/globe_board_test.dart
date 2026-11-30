import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_answer_input.dart';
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
import 'package:lamma/features/quiz/domain/quiz_enums.dart';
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

GlobeController _controllerOf(WidgetTester tester) {
  final paint = find
      .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
      .first;
  return (tester.widget<CustomPaint>(paint).painter! as GlobePainter).controller;
}

const _arabRegions = [Region(id: 'EG', svgId: 'EG'), Region(id: 'SA', svgId: 'SA')];

MatchItem _mapItem(int idx) => MatchItem(
  item: QuizItem(
    id: 'q$idx',
    prompt: const ItemPrompt(kind: PromptKind.text, text: 'Where?'),
    input: const ItemInput(kind: InputKind.tapRegion),
  ),
  itemIdx: idx,
  mapAssetId: 'map-arab-world',
  regions: _arabRegions,
);

class _NoPaint extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {}

  @override
  bool shouldRepaint(_NoPaint old) => false;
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
        // The sphere stays inside its box, never under the HUD.
        final clip = find.descendant(
          of: find.byType(GlobeQuizBoard),
          matching: find.byType(ClipRect),
        );
        expect(find.descendant(of: clip.first, matching: find.byType(GlobeView)), findsOneWidget);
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

  testWidgets('the governorates map zooms far past the world limit, and no further', (
    tester,
  ) async {
    final egypt = _globe('egypt-governorates');
    await pumpScreen(
      tester,
      SizedBox(
        height: 520,
        child: GlobeQuizBoard(
          mapAssetId: 'map-egypt-governorates',
          regions: [for (final r in egypt.regions) Region(id: r.id, svgId: r.id)],
          fallback: (_) => const Text('flat'),
        ),
      ),
      overrides: [
        ..._globeOverrides(),
        globeDataProvider('egypt-governorates').overrideWith((ref) async => egypt),
        mapAssetProvider('map-egypt-governorates').overrideWith(
          (ref) async => const MapAsset(id: 'map-egypt-governorates', slug: 'egypt-governorates'),
        ),
      ],
    );
    await settle(tester);
    final ctrl = _controllerOf(tester);
    final opening = ctrl.camera;
    expect(opening.zoom, greaterThan(2));
    expect(ctrl.maxZoom, GlobeCamera.zoomLimitFor(opening.zoom));
    expect(ctrl.maxZoom, greaterThanOrEqualTo(20));

    // The + button (×1.6 a press; with motion off each press lands at once).
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byIcon(LammaIcons.add));
      await tester.pump();
    }
    expect(ctrl.camera.zoom, closeTo(opening.zoom * 6.5536, 1e-6));
    expect(ctrl.camera.zoom, greaterThan(GlobeCamera.maxZoom));
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.byIcon(LammaIcons.add));
      await tester.pump();
    }
    expect(ctrl.camera.zoom, ctrl.maxZoom);

    // A wide pinch from the opening view stops at the same limit.
    ctrl.set(opening);
    final center = tester.getCenter(find.byType(GlobeView));
    final a = await tester.startGesture(center - const Offset(10, 0), pointer: 1);
    final b = await tester.startGesture(center + const Offset(10, 0), pointer: 2);
    await tester.pump();
    for (var i = 1; i <= 20; i++) {
      await a.moveTo(center - Offset(10.0 + 30 * i, 0));
      await b.moveTo(center + Offset(10.0 + 30 * i, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump();
    expect(ctrl.camera.zoom, ctrl.maxZoom);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quick second tap zooms in around it and never answers again', (tester) async {
    final answers = <String>[];
    await pumpScreen(
      tester,
      SizedBox(
        height: 520,
        child: GlobeQuizBoard(
          mapAssetId: 'map-arab-world',
          regions: _arabRegions,
          onRegionTap: answers.add,
          fallback: (_) => const Text('flat'),
        ),
      ),
      overrides: _globeOverrides(),
    );
    await settle(tester);
    final ctrl = _controllerOf(tester);
    final before = ctrl.camera.zoom;
    final at = _screenPointOf(tester, 27, 30);

    await tester.tapAt(at);
    // Answered on the tap itself: nothing waits to see whether a second one follows.
    expect(answers, ['EG']);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(at + const Offset(6, -4));
    await tester.pump();
    expect(answers, ['EG']);
    expect(ctrl.camera.zoom, closeTo(before * 2, 1e-6));
    // Egypt stays under the finger.
    expect((_screenPointOf(tester, 27, 30) - at).distance, lessThan(12));

    // Past the window a tap is a tap again.
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(at);
    await tester.pump();
    expect(answers, ['EG', 'EG']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a live match keeps the camera from one map question to the next', (tester) async {
    final shown = ValueNotifier((idx: 0, match: 'm1'));
    addTearDown(shown.dispose);
    await pumpScreen(
      tester,
      Scaffold(
        body: ValueListenableBuilder(
          valueListenable: shown,
          builder: (_, v, _) => LiveAnswerInput(
            key: ValueKey('input-${v.match}-${v.idx}'),
            item: _mapItem(v.idx),
            matchId: v.match,
            answered: false,
            onAnswer: (_) async {},
          ),
        ),
      ),
      overrides: _globeOverrides(),
    );
    await settle(tester);
    final first = _controllerOf(tester);
    final opening = first.camera;
    final limit = first.maxZoom;
    expect(opening.zoom, greaterThan(1));
    first
      ..zoomTo(opening.zoom * 3)
      ..rotateBy(dLat: 1, dLng: -2);
    final left = first.camera;

    // The next question builds a new board: it opens where the player left off.
    shown.value = (idx: 1, match: 'm1');
    await tester.pump();
    final second = _controllerOf(tester);
    expect(second, isNot(same(first)));
    expect(second.camera, left);
    await settle(tester);
    expect(second.camera, left);
    expect(second.maxZoom, limit);

    // Another match frames the map afresh.
    shown.value = (idx: 0, match: 'm2');
    await tester.pump();
    await settle(tester);
    expect(_controllerOf(tester).camera, opening);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a tap on the zoomed, panned flat map lands under the finger', (tester) async {
    final viewer = TransformationController();
    addTearDown(viewer.dispose);
    Offset? got;
    await pumpScreen(
      tester,
      Center(
        child: FlatMapViewport(
          viewBox: const Rect.fromLTWH(10, 20, 200, 100),
          scale: 1.5,
          controller: viewer,
          painter: _NoPaint(),
          onTap: (p) => got = p,
        ),
      ),
    );
    viewer.value = Matrix4.diagonal3Values(2, 2, 1)..setTranslationRaw(-60, -30, 0);
    await tester.pump();
    final origin = tester.getTopLeft(find.byType(FlatMapViewport));
    await tester.tapAt(origin + const Offset(100, 50));
    // (100, 50) on screen is (80, 40) of the unzoomed map, which is drawn at ×1.5 from (10, 20).
    expect(got, isNotNull);
    expect(got!.dx, closeTo(80 / 1.5 + 10, 1e-6));
    expect(got!.dy, closeTo(40 / 1.5 + 20, 1e-6));
  });
}
