import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Badge;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma/core/network/paged.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/theme/lamma_look.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/discover/data/discover_repository.dart';
import 'package:lamma/features/discover/domain/discover.dart';
import 'package:lamma/features/home/presentation/home_tab.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/monetization/data/subscription_repository.dart';
import 'package:lamma/features/play/domain/answer_payload.dart';
import 'package:lamma/features/play/domain/play_models.dart';
import 'package:lamma/features/play/engine/play_session.dart';
import 'package:lamma/features/play/engine/play_session_state.dart';
import 'package:lamma/features/play/engine/reveal_hold.dart';
import 'package:lamma/features/play/presentation/play_screen.dart';
import 'package:lamma/features/play/presentation/results_screen.dart';
import 'package:lamma/features/play/renderers/paged_renderer.dart';
import 'package:lamma/features/profile/presentation/me_tab.dart';
import 'package:lamma/features/progress/data/progress_repository.dart';
import 'package:lamma/features/progress/domain/progress.dart';
import 'package:lamma/features/quiz/data/quiz_repository.dart';
import 'package:lamma/features/quiz/domain/mode.dart';
import 'package:lamma/features/quiz/domain/quiz_detail.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/data/rooms_repository.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/features/social/data/social_repository.dart';
import 'package:lamma/shared/audio/sfx_service.dart';
import 'package:lamma/shared/widgets/globe/globe_data.dart';
import 'package:lamma/shared/widgets/globe/globe_loader.dart';
import 'package:lamma/shared/widgets/globe/globe_painter.dart';
import 'package:lamma/shared/widgets/globe/globe_projection.dart';
import 'package:lamma/shared/widgets/globe/globe_view.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show DifficultyLevel;
import 'package:mocktail/mocktail.dart';

import 'harness.dart';
import 'party_fixtures.dart';
import 'store_fixtures.dart';

const _out = 'build/store/raw';

const _devices = [Device.iphone, Device.duoOuter, Device.duoInner];

List<Object> _homeData() => [
  discoverFeedProvider.overrideWith((ref) async => storeFeed),
  dailyProvider.overrideWith((ref) async => storeDaily),
  progressProvider.overrideWith((ref) async => storeProgress),
  playHistoryProvider.overrideWith((ref) async => storeHistory()),
  modesProvider().overrideWith((ref) async => storeModes),
  myRoomsProvider.overrideWith((ref) async => storeRooms),
  publicRoomsProvider.overrideWith((ref) async => const Paged(items: [])),
  friendsProvider.overrideWith((ref) async => storeFriends),
  friendRequestsProvider.overrideWith((ref) async => storeRequests),
];

/// The app's tab shell with [tab] shown at [at]; the other tabs are blank.
GoRouter _shell(Widget tab, {String at = Routes.home}) => GoRouter(
  initialLocation: at,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => MainShell(shell: shell),
      branches: [
        for (final path in [Routes.home, Routes.discover, Routes.studio, Routes.me])
          StatefulShellBranch(
            routes: [
              GoRoute(path: path, builder: (_, _) => path == at ? tab : const SizedBox.shrink()),
            ],
          ),
      ],
    ),
  ],
);

class _Repo extends Mock implements QuizRepository;

class _Version extends ProgressVersion {
  @override
  int build() => 0;
}

class _SoundOff extends SoundEnabled {
  @override
  bool build() => false;
}

List<Object> _playData(String slug, {String? layout}) {
  final detail = catalogDetail(slug, layout: layout);
  final repo = _Repo();
  when(() => repo.submitPlay(any(), any())).thenAnswer(
    (_) async => const PlayResult(playId: 'p1', score: 9, maxScore: 10, correct: 9, total: 10),
  );
  return [
    quizDetailProvider(detail.card.id).overrideWith((ref) async => detail),
    quizRepositoryProvider.overrideWithValue(repo),
    progressVersionProvider.overrideWith(_Version.new),
    soundEnabledProvider.overrideWith(_SoundOff.new),
    revealHoldPolicyProvider.overrideWithValue(const RevealHoldPolicy()),
  ];
}

Future<void> _frames(WidgetTester tester, int count, [int ms = 100]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(Duration(milliseconds: ms));
  }
}

/// The real globe: shader, texture and borders, loaded in real time.
Future<List<Object>> _globe(WidgetTester tester) async {
  late final ui.FragmentProgram? shader;
  late final ui.Image texture;
  await tester.runAsync(() async {
    try {
      shader = await ui.FragmentProgram.fromAsset('shaders/globe.frag');
    } catch (e) {
      stdout.writeln('no shader: $e');
      shader = null;
    }
    final bytes = await rootBundle.load('assets/maps/globe/earth_2048.jpg');
    texture = await decodeImageFromList(bytes.buffer.asUint8List());
  });
  GlobeData data(String slug) =>
      GlobeData.decode(File('assets/maps/globe/$slug.bin').readAsBytesSync().buffer.asByteData());
  return [
    globeDataProvider('world').overrideWith((ref) async => data('world')),
    globeShaderProvider.overrideWith((ref) async => shader),
    globeTextureProvider(2048).overrideWith((ref) async => texture),
    globeTextureProvider(1024).overrideWith((ref) async => texture),
    mapAssetProvider('map-arab-world').overrideWith(
      (ref) async => const MapAsset(
        id: 'map-arab-world',
        slug: 'arab-world',
        nameAr: 'العالم العربي',
        nameEn: 'Arab World',
      ),
    ),
  ];
}

/// Where a latitude/longitude sits on screen for the globe being shown.
Offset _onGlobe(WidgetTester tester, double lat, double lng) {
  final paint = find
      .descendant(of: find.byType(GlobeView), matching: find.byType(CustomPaint))
      .first;
  final painter = tester.widget<CustomPaint>(paint).painter! as GlobePainter;
  final rect = tester.getRect(paint);
  final (pos, _) = GlobeProjection(
    camera: painter.controller.camera,
    size: rect.size,
  ).projectLatLng(lat, lng);
  return rect.topLeft + pos;
}

void main() {
  setUpAll(() async {
    registerFallbackValue(FakePlayRequest());
    await loadAppFonts();
  });

  for (final device in _devices) {
    final dir = '$_out/${device.name}';

    testWidgets('lobby ${device.name}', (tester) async {
      await pumpStoreScreen(
        tester,
        const RoomLobbyScreen(roomId: 'r1'),
        device: device,
        overrides: [
          roomControllerProvider('r1').overrideWith(_Room.new),
          callControllerProvider('r1').overrideWith(_Call.new),
          entitlementsProvider.overrideWith((ref) async => const Entitlements()),
          quizDetailProvider('egyptian-film-quotes').overrideWith(
            (ref) async => QuizDetail(
              card: storeQuiz(
                'egyptian-film-quotes',
                'مين قال الإفيه ده؟',
                'movies',
                items: 16,
                plays: 12840,
              ),
            ),
          ),
          modeByRefProvider('party').overrideWith((ref) async => _partyMode),
          modesProvider(format: 'CLASSIC').overrideWith((ref) async => const [_partyMode]),
        ],
      );
      await _frames(tester, 20);
      await shoot(tester, '$dir/lobby.png');
    });

    testWidgets('me ${device.name}', (tester) async {
      await pumpStoreScreen(
        tester,
        const MeTab(),
        device: device,
        router: _shell(const MeTab(), at: Routes.me),
        overrides: [
          progressProvider.overrideWith((ref) async => _meProgress),
          friendRequestsProvider.overrideWith((ref) async => storeRequests),
          friendsProvider.overrideWith((ref) async => storeFriends),
        ],
      );
      await _frames(tester, 20);
      await shoot(tester, '$dir/me.png');
    });

    testWidgets('blossom ${device.name}', (tester) async {
      await pumpStoreScreen(
        tester,
        const HomeTab(),
        device: device,
        look: LammaLook.blossom,
        router: _shell(const HomeTab()),
        overrides: _homeData(),
      );
      await shoot(tester, '$dir/blossom_home.png');
    });

    testWidgets('results ${device.name}', (tester) async {
      final state = _played();
      await pumpStoreScreen(
        tester,
        const ResultsScreen(quizId: 'egyptian-film-quotes', modeRef: 'classic'),
        device: device,
        overrides: [
          playSessionProvider(const PlayArgs(quizId: 'egyptian-film-quotes', modeRef: 'classic'))
              .overrideWith(() => _Session(state)),
          soundEnabledProvider.overrideWith(_SoundOff.new),
          badgeUnlockQueueProvider.overrideWith(_NoBadges.new),
        ],
      );
      await _frames(tester, 30);
      await shoot(tester, '$dir/results.png');
    });

    for (final (name, state) in [
      ('party_answers', partyState('LOCKED', closed: true)),
      ('party_judge', partyState('REVEAL', closed: true, reveal: partyReveal)),
      ('party_scores', partyState('LEADERBOARD', reveal: partyReveal)),
      ('party_stakes', partyState('FINALE_WAGER', itemIdx: 7, finale: partyOnTable)),
      ('party_winner', partyState('PODIUM', itemIdx: 8, reveal: partyReveal, podium: partyPodium)),
    ]) {
      testWidgets('$name ${device.name}', (tester) async {
        await pumpStoreScreen(
          tester,
          const LiveMatchScreen(matchId: 'm1', party: true),
          device: device,
          overrides: [matchControllerProvider('m1').overrideWith(() => _Match(state))],
        );
        await _frames(tester, 20);
        await shoot(tester, '$dir/$name.png');
      });
    }

    testWidgets('home ${device.name}', (tester) async {
      await pumpStoreScreen(
        tester,
        const HomeTab(),
        device: device,
        router: _shell(const HomeTab()),
        overrides: _homeData(),
      );
      await shoot(tester, '$dir/home.png');
    });

    testWidgets('list ${device.name}', (tester) async {
      const slug = 'arab-capitals-list';
      final answers = catalogAnswers(slug);
      await pumpStoreScreen(
        tester,
        const PlayScreen(quizId: slug, modeRef: 'classic'),
        device: device,
        overrides: _playData(slug),
      );
      await _frames(tester, 40);
      for (final id in ['c1', 'c2', 'c4', 'c5', 'c8', 'c10', 'c11', 'c14', 'c17', 'c3', 'c16']) {
        await tester.enterText(find.byType(TextField).first, answers[id]!);
        await _frames(tester, 12, 60);
      }
      await tester.enterText(find.byType(TextField).first, 'صنع');
      await _frames(tester, 20, 100);
      await shoot(tester, '$dir/list.png');
      await finish(tester);
    });

    testWidgets('typed ${device.name}', (tester) async {
      const slug = 'egyptian-film-quotes';
      final answers = catalogAnswers(slug);
      await pumpStoreScreen(
        tester,
        const PlayScreen(quizId: slug, modeRef: 'classic'),
        device: device,
        overrides: _playData(slug),
      );
      await _frames(tester, 40);
      for (final id in ['q1', 'q2']) {
        await tester.enterText(find.byType(TextField).first, answers[id]!);
        await _frames(tester, 12, 60);
        await tester.tap(find.byKey(AnswerPanel.nextKey));
        await _frames(tester, 12, 60);
      }
      await tester.enterText(find.byType(TextField).first, answers['q3']!);
      await _frames(tester, 12, 60);
      await shoot(tester, '$dir/typed.png');
      await finish(tester);
    });

    testWidgets('map ${device.name}', (tester) async {
      const slug = 'arab-countries-map';
      final globe = await _globe(tester);
      await pumpStoreScreen(
        tester,
        const PlayScreen(quizId: slug, modeRef: 'classic'),
        device: device,
        overrides: [..._playData(slug), ...globe],
      );
      await _frames(tester, 40);
      for (final (lat, lng) in [(26.5, 29.8), (24.0, 44.5), (28.0, 2.6), (15.8, 30.0)]) {
        await tester.tapAt(_onGlobe(tester, lat, lng));
        await _frames(tester, 20, 60);
      }
      await _frames(tester, 30, 100);
      await shoot(tester, '$dir/map.png');
      await finish(tester);
    });
  }
}

class _Session extends PlaySession {
  _Session(this.preset);

  final PlaySessionState preset;

  @override
  PlaySessionState build(PlayArgs args) => preset;
}

class _NoBadges extends BadgeUnlockQueue {
  @override
  List<Map<String, dynamic>> build() => const [];
}

class _Match extends MatchController {
  _Match(this.initial);

  final LiveMatchState initial;

  @override
  LiveMatchState build(String matchId) => initial;

  @override
  Future<void> resync() async {}
}

PlaySessionState _played() {
  final detail = catalogDetail('egyptian-film-quotes');
  final items = detail.doc!.items;
  final answers = catalogAnswers('egyptian-film-quotes');
  return PlaySessionState(
    status: PlayStatus.submitted,
    detail: detail,
    mode: detail.modes.first,
    items: items,
    difficulty: DifficultyLevel.medium,
    answers: {
      for (final (i, item) in items.indexed)
        item.id: ItemAnswer(
          payload: TextAnswer(answers[item.id]!),
          latencyMs: 4000,
          correct: i != 4 && i != 11,
          points: i != 4 && i != 11 ? 1000 : 0,
        ),
    },
    result: PlayResult(
      playId: 'p1',
      score: 14200,
      maxScore: 16000,
      correct: 14,
      total: 16,
      bestStreak: 9,
      xpAwarded: 140,
      rank: 3,
      perItem: [
        for (final (i, item) in items.indexed)
          PerItemResult(
            itemId: item.id,
            points: i != 4 && i != 11 ? 1000 : 0,
            isCorrect: i != 4 && i != 11,
          ),
      ],
      progress: const ProgressDelta(
        streak: {'currentStreak': 12, 'isNewDay': true},
        level: {'level': 9, 'previousLevel': 8},
      ),
    ),
  );
}

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: const Room(
        id: 'r1',
        code: 'LMMA26',
        settings: RoomSettings(
          maxPlayers: 8,
          nextQuizId: 'egyptian-film-quotes',
          nextModeId: 'party',
          nextPartyFlow: 'table',
          nextHostPlays: true,
          nextItemCount: 8,
          nextItemSeconds: 30,
        ),
      ),
      players: [
        for (final p in partyPlayers)
          RoomPlayer(
            userId: p.userId,
            name: p.name,
            role: p.userId == 'u1' ? 'HOST' : 'PLAYER',
            connected: true,
          ),
      ],
      me: const {'role': 'HOST'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;

  @override
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async => null;
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

const _partyMode = Mode(
  id: 'party',
  slug: 'party',
  name: 'لمّة',
  rules: {
    'timer': {'kind': 'perItem', 'seconds': 30},
    'party': {'enabled': true, 'hostPlays': true, 'flow': 'table'},
  },
);

const _meProgress = Progress(
  xp: 48200,
  coins: 260,
  level: 9,
  xpIntoLevel: 640,
  xpForNextLevel: 900,
  streak: Streak(currentStreak: 12, longestStreak: 21, playedToday: true),
  league: LeagueStatus(
    league: League(tier: 'GOLD', size: 30, promoteCutoff: 7, demoteCutoff: 25, myRank: 2),
  ),
  badges: [
    Badge(slug: 'first-play', name: 'أول لعبة', icon: '🎮', level: 1),
    Badge(slug: 'streak-7', name: 'أسبوع كامل', icon: '🐈', level: 2, maxLevel: 3),
    Badge(slug: 'geo', name: 'رحّالة', icon: '🌍', level: 3, maxLevel: 3),
    Badge(slug: 'perfect', name: 'العلامة الكاملة', icon: '💯', level: 1),
    Badge(slug: 'party', name: 'ملك اللمّة', icon: '👑', level: 2, maxLevel: 3),
    Badge(slug: 'films', name: 'سينمائي', icon: '🎬', level: 1, maxLevel: 3),
  ],
  badgeCount: 17,
  badgeTotal: 140,
);

class FakePlayRequest extends Fake implements PlayRequest;
