import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/theme/theme.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/showdown/presentation/showdown_screen.dart';
import 'package:lamma/shared/motion/motion.dart';
import 'package:lamma/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

const _questions = ['Longest river?', 'Red planet?', 'Largest ocean?'];

const _players = [
  {'userId': 'u1', 'name': 'Mona', 'role': 'HOST', 'score': 0},
  {'userId': 'u2', 'name': 'Omar', 'role': 'PLAYER', 'score': 0},
];

Map<String, dynamic> _joinAck({String? matchId}) => {
  'ok': true,
  'snapshot': {
    'room': {
      'id': 'r1',
      'code': 'SDABCD',
      'hostUserId': 'u1',
      'settings': {'maxPlayers': 2},
      'currentMatchId': ?matchId,
    },
    'players': _players,
    'me': {'role': 'PLAYER'},
  },
  'match': null,
};

Map<String, dynamic> _item(int i) => {
  'matchId': 'm1',
  'itemIdx': i,
  'timeLimitMs': 15000,
  'preload': const <Object>[],
  'item': {
    'id': 'q$i',
    'prompt': {'kind': 'text', 'text': _questions[i]},
    'input': {
      'kind': 'mcq',
      'options': [
        {'id': 'a', 'text': 'A$i'},
        {'id': 'b', 'text': 'B$i'},
      ],
    },
  },
};

/// The queue screen and the match screen on the app's own two routes, for one player.
Future<FakeGameSocket> _open(WidgetTester tester, {FakeGameSocket? socket}) async {
  final s = socket ?? FakeGameSocket();
  addTearDown(s.closeEvents);
  s.acks.putIfAbsent(
    'room:join',
    () =>
        (_) => AckOk(_joinAck()),
  );
  tester.view
    ..physicalSize = const Size(390 * 3, 1600 * 3)
    ..devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues(const {});
  final store = await Prefs.load();
  final router = GoRouter(
    initialLocation: '/showdown',
    routes: [
      GoRoute(path: '/showdown', builder: (_, _) => const ShowdownScreen()),
      GoRoute(
        path: '/match/:id',
        builder: (_, st) => LiveMatchScreen(
          matchId: st.pathParameters['id']!,
          roomId: st.uri.queryParameters['room'],
          showdown: st.uri.queryParameters['showdown'] == '1',
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(store),
        authControllerProvider.overrideWith(() => FixedAuth(memberAuth())),
        gameSocketProvider.overrideWithValue(s),
        analyticsProvider.overrideWithValue(SilentAnalytics()),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        theme: buildLammaTheme(Brightness.light),
        locale: en,
        supportedLocales: L10n.supportedLocales,
        localizationsDelegates: L10n.localizationsDelegates,
        builder: (context, child) => MotionScope(
          scale: MotionScale.off,
          child: LammaBackground(child: child!),
        ),
      ),
    ),
  );
  await settle(tester);
  return s;
}

void _matched(FakeGameSocket s) => s.push('showdown:matched', {
  'roomId': 'r1',
  'code': 'SDABCD',
  'quizId': 'quiz1',
  'isBot': false,
  'opponent': {'id': 'u2', 'name': 'Omar'},
});

void _pending(FakeGameSocket s) => s.push('match:pending', {'matchId': 'm1', 'roomId': 'r1'});

/// The rest of the match as the server sends it to both players.
Future<void> _playAll(WidgetTester tester, FakeGameSocket s, {int from = 0}) async {
  if (from == 0) {
    s.push('match:started', {
      'matchId': 'm1',
      'quiz': {'id': 'quiz1', 'lang': 'en'},
      'mode': {'id': 'showdown'},
      'rules': <String, dynamic>{},
      'players': _players,
      'itemCount': 3,
      'itemTimeMs': 15000,
    });
    await tester.pump();
  }
  for (var i = from; i < _questions.length; i++) {
    for (final phase in const ['ROUND_INTRO', 'QUESTION']) {
      s.push('match:phase', {
        'matchId': 'm1',
        'phase': phase,
        'phaseSeq': i * 2 + (phase == 'QUESTION' ? 3 : 2),
        'itemIdx': i,
        'itemCount': 3,
        'endsAt': DateTime.now().add(const Duration(minutes: 1)).millisecondsSinceEpoch,
      });
      if (phase == 'ROUND_INTRO') s.push('match:item', _item(i));
      await settle(tester);
    }
    expect(find.text(_questions[i]), findsOneWidget, reason: 'question ${i + 1} is on the screen');
    expect(find.text('A$i'), findsOneWidget);
  }
}

void main() {
  testWidgets('both players of a 1v1 get every question', (tester) async {
    // One hears the two events apart, the other both in the same frame: which one a player
    // gets depends on their connection, and only the first used to reach the match.
    for (final gap in const [Duration(milliseconds: 40), Duration.zero]) {
      final s = await _open(tester);
      _matched(s);
      if (gap > Duration.zero) await tester.pump(gap);
      _pending(s);
      await settle(tester);
      expect(find.byType(LiveMatchScreen), findsOneWidget, reason: 'gap $gap');
      expect(tester.takeException(), isNull);
      await _playAll(tester, s);
      expect(s.payloadsOf('match:media_ready').map((p) => p['itemIdx']), [0, 1, 2]);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the player who completes the pair opens the match from the queue answer', (
    tester,
  ) async {
    final s = FakeGameSocket();
    s.acks['showdown:queue'] = (_) => const AckOk({
      'ok': true,
      'queued': true,
      'matched': {'roomId': 'r1', 'matchId': 'm1'},
    });
    await _open(tester, socket: s);
    await settle(tester);
    expect(find.byType(LiveMatchScreen), findsOneWidget);
    expect(s.payloadsOf('room:join'), hasLength(1));
    await _playAll(tester, s);
  });

  testWidgets('a match that started before the join is taken from the room', (tester) async {
    final s = FakeGameSocket()..acks['room:join'] = (_) => AckOk(_joinAck(matchId: 'm1'));
    await _open(tester, socket: s);
    _matched(s);
    await settle(tester);
    expect(find.byType(LiveMatchScreen), findsOneWidget);
  });

  testWidgets('a dropped connection comes back to the room, and to the next question', (
    tester,
  ) async {
    final s = await _open(tester);
    _matched(s);
    _pending(s);
    await settle(tester);
    // The queue screen is gone by now; the match holds the room on its own.
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ShowdownScreen), findsNothing);
    expect(s.currentRoomId, 'r1');
    await s.rejoin();
    expect(s.payloadsOf('room:join'), hasLength(2));
    await _playAll(tester, s);
  });

  testWidgets('a question that never arrived is asked for again', (tester) async {
    final s = await _open(tester);
    _matched(s);
    _pending(s);
    await settle(tester);
    s.acks['match:resync'] = (_) => AckOk({
      'ok': true,
      'snapshot': {
        'matchId': 'm1',
        'phase': 'QUESTION',
        'phaseSeq': 3,
        'itemIdx': 0,
        'itemCount': 3,
        'item': _item(0)['item'],
        'itemTimeMs': 15000,
        'players': _players,
      },
    });
    s.push('match:phase', {
      'matchId': 'm1',
      'phase': 'QUESTION',
      'phaseSeq': 3,
      'itemIdx': 0,
      'itemCount': 3,
    });
    await settle(tester);
    expect(find.text(_questions[0]), findsOneWidget);
  });

  testWidgets('a room that cannot be entered ends the wait', (tester) async {
    final s = FakeGameSocket()
      ..acks['room:join'] = (_) => const AckErr(code: 'ROOM_NOT_FOUND', message: '');
    await _open(tester, socket: s);
    _matched(s);
    await settle(tester);
    expect(find.byType(ShowdownScreen), findsOneWidget);
    expect(find.text('Omar'), findsNothing);
  });
}
