import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lamma/app/bootstrap.dart' as app;
import 'package:lamma/core/app_mode/app_mode.dart';
import 'package:lamma/core/config/env.dart';
import 'package:lamma/core/l10n/l10n.dart';
import 'package:lamma/core/router/routes.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/core/socket/game_event.dart';
import 'package:lamma/core/socket/game_socket.dart';
import 'package:lamma/core/storage/prefs.dart';
import 'package:lamma/core/storage/token_store.dart';
import 'package:lamma/features/boards/data/solo_board_controller.dart';
import 'package:lamma/features/boards/domain/board_models.dart';
import 'package:lamma/features/boards/presentation/ink_canvas.dart';
import 'package:lamma/features/boards/presentation/quick_eye_board.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:lamma/features/home/presentation/main_shell.dart';
import 'package:lamma/features/match/data/match_controller.dart';
import 'package:lamma/features/match/domain/match_models.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/presentation/room_lobby_screen.dart';
import 'package:lamma/shared/widgets/widgets.dart';

/// The games with no quiz, played by touch in the real app: alone, then hosting a room against
/// a second player. Nothing is faked, so what only a device runs (the picture cache, the socket,
/// the keyboard) is tested too.
///
/// It needs the local backend, seeded with its content, and that content's answers, which no
/// phone is ever sent:
///
///   dart run tool/drive/game_answers.dart ../lamma-backend
///   flutter test integration_test/games_test.dart --dart-define-from-file=env/dev.json -d DEVICE
///
/// An Android emulator reaches both through `adb reverse tcp:3100 tcp:3100` and `tcp:3111`.
const _answersUrl = String.fromEnvironment(
  'GAME_ANSWERS_URL',
  defaultValue: 'http://127.0.0.1:3111',
);

final _http = Dio();
late List<dynamic> _photos;
late List<dynamic> _words;
late List<dynamic> _pairs;

Future<Map<String, dynamic>> _content(String file) async =>
    (await _http.get<Map<String, dynamic>>('$_answersUrl/$file')).data!;

List<Offset> _spotsOf(String photo) => [
  for (final s
      in (_photos.firstWhere((p) => (p as Map)['id'] == photo) as Map)['spots'] as List<dynamic>)
    Offset(((s as Map)['x'] as num).toDouble(), (s['y'] as num).toDouble()),
];

/// A place on the photo far from every change.
Offset _nowhere(List<Offset> spots) {
  for (final y in const [0.05, 0.95, 0.5, 0.25, 0.75]) {
    for (final x in const [0.06, 0.94, 0.5, 0.25, 0.75]) {
      if (spots.every((s) => (s - Offset(x, y)).distance > 0.28)) return Offset(x, y);
    }
  }
  return const Offset(0.02, 0.02);
}

/// What goes with a card: the picture's riddle, or the riddle's picture.
bool _match(MemoryFace a, MemoryFace b) {
  final (picture, riddle) = a.isPicture ? (a, b) : (b, a);
  return picture.isPicture &&
      !riddle.isPicture &&
      _pairs.any((p) => (p as Map)['name'] == picture.name && p['clue'] == riddle.text);
}

typedef _Player = ({String id, String token, String refresh});

Future<_Player> _signIn(String email) async {
  final d = (await _http.post<Map<String, dynamic>>(
    '${Env.apiUrl}/auth/login',
    data: {'email': email, 'password': 'Passw0rd!'},
  )).data!;
  return (
    id: (d['user'] as Map)['id'] as String,
    token: d['accessToken'] as String,
    refresh: d['refreshToken'] as String,
  );
}

/// The second player: only what the server tells anyone in the room.
class _Friend {
  _Friend(this.who) : socket = GameSocket(tokenProvider: () => who.token) {
    socket
      ..connect()
      ..events.listen((e) {
        final d = e is MatchEvent ? e.data : null;
        if (e.name == 'match:phase' && d!['board'] is Map) {
          board = Map<String, dynamic>.from(d['board'] as Map);
          phase = d['phase'] as String;
        }
        if (e.name == 'match:draw_word') word = d!['word'] as String;
      });
  }

  final _Player who;
  final GameSocket socket;
  Map<String, dynamic> board = const {};
  String phase = '';
  String? word;

  Future<Map<String, dynamic>> move(String matchId, Map<String, dynamic> move) async {
    final ack = await socket.emitAck('match:board_move', {
      'matchId': matchId,
      'round': board['round'],
      ...move,
    });
    return switch (ack) {
      AckOk(:final data) => data,
      AckErr(:final code) => {'status': code},
    };
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> until(
    WidgetTester tester,
    bool Function() done,
    String what, {
    Duration limit = const Duration(seconds: 25),
  }) async {
    final end = DateTime.now().add(limit);
    while (!done()) {
      if (DateTime.now().isAfter(end)) throw TestFailure('timed out: $what');
      await tester.pump(const Duration(milliseconds: 60));
    }
  }

  /// No toast and no error screen: what went wrong would be said in one of them.
  void fine(String after) {
    final toast = find.descendant(of: find.byType(SnackBar), matching: find.byType(Text));
    expect(
      [for (final e in toast.evaluate()) (e.widget as Text).data],
      isEmpty,
      reason: 'a toast after: $after',
    );
    expect(find.byKey(const ValueKey('failed')), findsNothing, reason: 'an error after: $after');
  }

  GoRouter router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Navigator).first));
  ProviderContainer providers(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

  Future<void> tapPicture(WidgetTester tester, String symbol) async {
    final art = find.descendant(
      of: find.byType(QuickEyeBoard),
      matching: find.byWidgetPredicate((w) => w is LammaEmoji && w.emoji == symbol),
    );
    await tester.tap(art.first);
    await tester.pump(const Duration(milliseconds: 60));
  }

  Future<void> tapPhoto(WidgetTester tester, Offset at, {int pane = 0}) async {
    final r = tester.getRect(find.byKey(ValueKey('diff-$pane')));
    await tester.tapAt(r.topLeft + Offset(at.dx * r.width, at.dy * r.height));
    await tester.pump(const Duration(milliseconds: 60));
  }

  /// Both photos are drawn, not a grey box or the "could not load" picture.
  bool photosDrawn(WidgetTester tester) => [0, 1].every((i) {
    final images = find.descendant(
      of: find.byKey(ValueKey('diff-$i')),
      matching: find.byType(RawImage),
    );
    return images.evaluate().any(
      (e) => ((e.renderObject! as RenderImage).image?.width ?? 0) >= 600,
    );
  });

  Future<void> send(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump(const Duration(milliseconds: 60));
  }

  late _Player me;
  late _Friend friend;

  setUpAll(() async {
    HttpOverrides.global = null;
    _photos = (await _content('spot-the-difference.json'))['photos'] as List<dynamic>;
    _words = (await _content('draw-words.json'))['words'] as List<dynamic>;
    _pairs = (await _content('memory-pairs.json'))['pairs'] as List<dynamic>;
    friend = _Friend(await _signIn('tester2@dev.local'));
  });

  /// The app from a cold start, signed in and past its intro, on [mode]'s side of Home.
  Future<void> start(WidgetTester tester, AppMode mode) async {
    me = await _signIn('tester1@dev.local');
    await TokenStore().save(accessToken: me.token, refreshToken: me.refresh);
    final prefs = await Prefs.load();
    await prefs.setOnboardingDone(true);
    await prefs.setPushAsked(true);
    await prefs.setLocale('ar-EG');
    await prefs.setAppMode(mode.name);
    final onError = FlutterError.onError;
    await app.bootstrap();
    // The app keeps its errors for its reports; here they fail the test.
    FlutterError.onError = onError;
    await until(tester, () => find.byType(MainShell).evaluate().isNotEmpty, 'Home');
    addTearDown(providers(tester).dispose);
  }

  // ─── Alone ────────────────────────────────────────────────────────

  group('alone', () {
    Future<SoloBoard Function()> play(WidgetTester tester, GameKey game) async {
      await start(tester, AppMode.solo);
      unawaited(router(tester).push(Routes.game(game.wire)));
      await until(
        tester,
        () => find.byKey(const ValueKey('game-alone')).evaluate().isNotEmpty,
        'the page of ${game.wire}',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('game-alone')));
      await tester.pump(const Duration(milliseconds: 400));
      final provider = soloBoardControllerProvider(game.board!);
      SoloBoard state() => providers(tester).read(provider);
      await until(
        tester,
        () => state().stage == SoloStage.playing || state().stage == SoloStage.failed,
        '${game.wire} starts',
        limit: const Duration(seconds: 40),
      );
      expect(state().error, isNull);
      fine('the start');
      return state;
    }

    Future<void> ended(WidgetTester tester, SoloBoard Function() state) async {
      await until(
        tester,
        () => find.byKey(const ValueKey('done')).evaluate().isNotEmpty,
        'the result',
        limit: const Duration(seconds: 80),
      );
      await tester.pump(const Duration(seconds: 3));
      expect(state().error, isNull);
      fine('the end');
    }

    testWidgets('Quick Eye', (tester) async {
      final state = await play(tester, GameKey.quickEye);
      final cards = state().board.cards;
      await tapPicture(tester, cards.first.firstWhere((s) => !cards.last.contains(s)));
      expect(state().board.misses, 1);
      await until(tester, () => !state().board.frozenAt(DateTime.now()), 'the freeze ends');
      // The ice lifts on the frame after.
      await tester.pump(const Duration(milliseconds: 100));
      while (state().stage == SoloStage.playing && state().score < 12) {
        final round = state().board.round;
        await tester.pump(const Duration(milliseconds: 250));
        await tapPicture(tester, sharedPicture(state().board.cards)!);
        expect(state().score, round + 1, reason: 'a right tap counts');
        await until(tester, () => state().board.round > round, 'the next two cards');
      }
      await ended(tester, state);
      expect(state().result!.correct, 12);
    });

    testWidgets('Spot the difference', (tester) async {
      final state = await play(tester, GameKey.spotTheDifference);
      await until(tester, () => photosDrawn(tester), 'both photos');
      final spots = _spotsOf(state().board.photo!.id);
      await tapPhoto(tester, _nowhere(spots));
      await until(tester, () => state().board.misses == 1, 'the miss');
      await until(tester, () => !state().board.frozenAt(DateTime.now()), 'the freeze ends');
      // The ice lifts on the frame after.
      await tester.pump(const Duration(milliseconds: 100));
      for (final (i, spot) in spots.indexed) {
        await tapPhoto(tester, spot, pane: i.isEven ? 0 : 1);
        await until(tester, () => state().board.found.length == i + 1, 'difference ${i + 1}');
        fine('difference ${i + 1}');
        await tester.pump(const Duration(milliseconds: 300));
      }
      await ended(tester, state);
      expect((state().result!.correct, state().result!.total), (5, 5));
    });

    testWidgets('Memory', (tester) async {
      final state = await play(tester, GameKey.memoryPairs);
      final seen = <int, MemoryFace>{};
      Future<void> turn(int card) async {
        await tester.tap(find.byKey(ValueKey('memory-$card')));
        await until(
          tester,
          () => state().board.table[card].face != null || state().board.table[card].takenBy != null,
          'card $card opens',
        );
        seen[card] = state().board.table[card].face ?? seen[card]!;
        await tester.pump(const Duration(milliseconds: 350));
      }

      for (var i = 0; i < state().board.table.length; i++) {
        await turn(i);
      }
      fine('every card turned over');
      while (state().stage == SoloStage.playing) {
        final left = [
          for (final (i, c) in state().board.table.indexed)
            if (c.takenBy == null) i,
        ];
        if (left.isEmpty) break;
        await turn(left.first);
        await turn(left.skip(1).firstWhere((i) => _match(seen[left.first]!, seen[i]!)));
      }
      await ended(tester, state);
      expect(state().result!.correct, state().result!.total);
    });

    testWidgets('Draw and guess', (tester) async {
      final state = await play(tester, GameKey.drawAndGuess);
      // The boxes say how long each part of a name is, which leaves a few to try.
      List<String> names() => [
        for (final w in _words)
          if (listEquals([
            for (final part in ((w as Map)['ar'] as String).split(RegExp(r'\s+')))
              part.runes.length,
          ], state().doodle!.letters['ar']))
            w['ar'] as String,
      ];
      var right = 0;
      for (var round = 0; round < state().doodles.length; round++) {
        await until(tester, () => state().board.round == round && !state().named, 'doodle $round');
        await tester.pump(const Duration(milliseconds: 700));
        switch (round % 4) {
          case 1:
            await send(tester, 'مش عارف');
            await tester.pump(const Duration(milliseconds: 500));
            fine('a wrong name');
            expect(state().named, isFalse);
          case 2:
            await tester.tap(find.byKey(const ValueKey('draw-pass')));
            await until(tester, () => state().named, 'its name');
            fine('a pass');
            continue;
        }
        for (final name in names()) {
          if (state().named) break;
          // Typed and sent, as a player does: the name is on its way before send is pressed.
          await tester.enterText(find.byType(TextField), name);
          // A right name is taken as it is typed, and send comes right after it. Every wrong one
          // is not sent too: the server would say to slow down.
          final taken = providers(tester)
              .read(soloBoardControllerProvider(BoardKind.draw).notifier)
              .isNaming;
          if (taken) await tester.testTextInput.receiveAction(TextInputAction.send);
          await tester.pump(const Duration(milliseconds: 20));
          fine('"$name"');
        }
        await until(tester, () => state().named, 'doodle $round named', limit: _itemLimit);
        if ((state().gained ?? 0) > 0) right++;
        fine('doodle $round');
      }
      await ended(tester, state);
      expect(state().result!.correct, right);
      expect(right, greaterThanOrEqualTo(6));
    });
  });

  // ─── In a room ────────────────────────────────────────────────────

  group('in a room', () {
    /// Hosts [game] from its page, has the friend join with the code, and starts it.
    Future<(String, LiveMatchState Function())> host(WidgetTester tester, GameKey game) async {
      await start(tester, AppMode.party);
      unawaited(router(tester).push(Routes.game(game.wire)));
      await until(
        tester,
        () => find.byKey(const ValueKey('game-friends')).evaluate().isNotEmpty,
        'the page of ${game.wire}',
      );
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.byKey(const ValueKey('game-friends')));
      await until(tester, () => find.byType(RoomLobbyScreen).evaluate().isNotEmpty, 'the lobby');
      final roomId = tester.widget<RoomLobbyScreen>(find.byType(RoomLobbyScreen)).roomId;
      final room = roomControllerProvider(roomId);
      await until(tester, () => providers(tester).read(room).state != null, 'the room');
      final code = providers(tester).read(room).state!.room.code;
      final joined = await friend.socket.emitAck('room:join', {'code': code});
      expect(joined, isA<AckOk<Map<String, dynamic>>>(), reason: '$joined');
      await until(
        tester,
        () => providers(tester).read(room).state!.players.length == 2,
        'the friend in the lobby',
      );
      await providers(tester).read(room.notifier).updateSettings({'nextBoardLength': 'SHORT'});
      await tester.pump(const Duration(seconds: 1));
      final l10n = tester.element(find.byType(RoomLobbyScreen)).l10n;
      final button = find.widgetWithText(LammaButton, l10n.play).last;
      await until(tester, () => tester.widget<LammaButton>(button).onPressed != null, 'start');
      await tester.tap(button);
      await until(tester, () => find.byType(LiveMatchScreen).evaluate().isNotEmpty, 'the match');
      final matchId = tester.widget<LiveMatchScreen>(find.byType(LiveMatchScreen)).matchId;
      LiveMatchState state() => providers(tester).read(matchControllerProvider(matchId));
      await until(tester, () => (state().board?.round ?? -1) >= 0, 'the first board');
      fine('the start');
      return (matchId, state);
    }

    bool over(LiveMatchState s) =>
        s.phaseKind == MatchPhase.podium || s.phaseKind == MatchPhase.ended;

    Future<void> ended(WidgetTester tester, LiveMatchState Function() state) async {
      await until(tester, () => over(state()), 'the podium', limit: const Duration(seconds: 60));
      await tester.pump(const Duration(seconds: 4));
      fine('the end');
      await friend.socket.emitAck('room:leave', const {});
    }

    testWidgets('Quick Eye', (tester) async {
      final (matchId, state) = await host(tester, GameKey.quickEye);
      var wrong = false;
      var mine = 0;
      while (!over(state())) {
        await until(
          tester,
          () => over(state()) || state().phaseKind == MatchPhase.boardPlay,
          'a deal',
        );
        if (over(state())) break;
        final b = state().board!;
        await tester.pump(const Duration(milliseconds: 500));
        if (!wrong) {
          wrong = true;
          await tapPicture(tester, b.cards.first.firstWhere((s) => !b.cards.last.contains(s)));
          await until(tester, () => state().board!.frozenAt(DateTime.now()), 'the freeze');
        }
        if (b.round % 3 == 2 || state().board!.frozenAt(DateTime.now())) {
          await until(tester, () => friend.board['round'] == b.round, 'the friend has it');
          final reply = await friend.move(matchId, {'symbol': sharedPicture(b.cards)});
          expect(reply['status'], 'right');
        } else {
          await tapPicture(tester, sharedPicture(b.cards)!);
          mine++;
        }
        await until(tester, () => state().board!.ended || state().board!.round != b.round, 'who');
        fine('deal ${b.round}');
      }
      expect(state().board!.scoreOf(me.id), mine);
      await ended(tester, state);
    });

    testWidgets('Spot the difference', (tester) async {
      final (matchId, state) = await host(tester, GameKey.spotTheDifference);
      while (!over(state())) {
        await until(
          tester,
          () => over(state()) || state().phaseKind == MatchPhase.boardPlay,
          'a photo',
        );
        if (over(state())) break;
        final b = state().board!;
        await until(tester, () => photosDrawn(tester), 'both photos of ${b.round}');
        final spots = _spotsOf(b.photo!.id);
        // Everyone starts together, once the cover is off.
        await tester.pump(const Duration(milliseconds: 4300));
        if (b.round == 0) {
          await tapPhoto(tester, _nowhere(spots));
          await until(tester, () => state().board!.frozenAt(DateTime.now()), 'the freeze');
          await until(tester, () => !state().board!.frozenAt(DateTime.now()), 'its end');
        }
        for (final (i, s) in spots.indexed) {
          if (i.isEven) {
            await tapPhoto(tester, s, pane: i ~/ 2 % 2);
          } else {
            expect((await friend.move(matchId, {'x': s.dx, 'y': s.dy}))['status'], 'right');
          }
          await until(tester, () => state().board!.found.length == i + 1, 'difference ${i + 1}');
        }
        fine('photo ${b.round}');
        await until(tester, () => over(state()) || state().board!.round != b.round, 'the next');
      }
      await ended(tester, state);
      expect(state().board!.scoreOf(me.id), greaterThan(0));
    });

    testWidgets('Memory', (tester) async {
      final (matchId, state) = await host(tester, GameKey.memoryPairs);
      final seen = <int, MemoryFace>{};
      void look() {
        for (final (i, c) in state().board!.table.indexed) {
          if (c.face case final face?) seen[i] = face;
        }
      }

      while (!over(state())) {
        await until(
          tester,
          () => over(state()) || state().phaseKind == MatchPhase.boardPlay,
          'a turn',
        );
        if (over(state())) break;
        final b = state().board!;
        final left = [
          for (final (i, c) in b.table.indexed)
            if (c.takenBy == null) i,
        ];
        (int, int)? pair;
        for (final i in left) {
          for (final j in left.where((j) => j > i)) {
            if (seen[i] != null && seen[j] != null && _match(seen[i]!, seen[j]!)) pair = (i, j);
          }
        }
        final fresh = left.where((i) => !seen.containsKey(i)).toList();
        final (one, two) =
            pair ?? (fresh.length > 1 ? (fresh[0], fresh[1]) : (left.first, left.skip(1).first));
        for (final card in [one, two]) {
          if (b.turn == me.id) {
            await tester.pump(const Duration(milliseconds: 250));
            await tester.tap(find.byKey(ValueKey('memory-$card')));
          } else {
            await until(tester, () => friend.board['round'] == b.round, 'the friend has it');
            expect((await friend.move(matchId, {'card': card}))['status'], 'open');
          }
          await until(tester, () {
            look();
            return state().board!.round != b.round ||
                state().board!.table[card].face != null ||
                state().board!.table[card].takenBy != null;
          }, 'card $card opens');
        }
        fine('turn ${b.round}');
        await until(tester, () {
          look();
          return over(state()) || state().board!.round != b.round;
        }, 'the next turn');
      }
      await ended(tester, state);
    });

    testWidgets('Draw and guess', (tester) async {
      final (matchId, state) = await host(tester, GameKey.drawAndGuess);
      var drew = 0;
      var guessed = 0;
      while (!over(state())) {
        await until(
          tester,
          () => over(state()) || state().phaseKind == MatchPhase.boardPlay,
          'a turn',
        );
        if (over(state())) break;
        final b = state().board!;
        final round = b.round;
        await until(tester, () => friend.board['round'] == round, 'the friend has it');
        if (b.drawer == me.id) {
          await until(tester, () => state().board!.word != null, 'my word');
          final pad = tester.getRect(find.byType(InkPad));
          final pen = await tester.startGesture(pad.center + const Offset(60, 0));
          for (var a = 0; a <= 12; a++) {
            await pen.moveTo(pad.center + Offset.fromDirection(a * math.pi / 6, 60));
            await tester.pump(const Duration(milliseconds: 30));
          }
          await pen.up();
          await tester.pump(const Duration(milliseconds: 600));
          fine('a line');
          expect((await friend.move(matchId, {'text': 'مش عارف'}))['status'], 'wrong');
          await until(tester, () => state().board!.guesses.isNotEmpty, 'the guess on my screen');
          final reply = await friend.move(matchId, {'text': state().board!.word});
          expect(reply['status'], 'right');
          drew++;
        } else {
          await until(tester, () => friend.word != null, "the friend's word");
          final ack = await friend.socket.emitAck('match:draw', {
            'matchId': matchId,
            'round': round,
            'lines': [
              {
                'id': 1,
                'c': 0,
                'w': 1,
                'p': [100, 100, 500, 500, 900, 100],
              },
            ],
          });
          expect(ack, isA<AckOk<Map<String, dynamic>>>(), reason: '$ack');
          await until(tester, () => !state().board!.ink.isEmpty, 'the drawing on my screen');
          await send(tester, 'مش عارف');
          await until(tester, () => state().board!.guesses.isNotEmpty, 'my wrong guess');
          fine('a wrong guess');
          final word = friend.word!;
          await send(tester, word);
          await until(
            tester,
            () => state().board!.guessed.containsKey(me.id) || state().board!.round != round,
            'my right guess',
          );
          fine('a right guess');
          guessed++;
        }
        friend.word = null;
        await until(tester, () => over(state()) || state().board!.round != round, 'the next turn');
      }
      expect(drew, greaterThan(0));
      expect(guessed, greaterThan(0));
      await ended(tester, state);
    });
  });
}

const _itemLimit = Duration(seconds: 30);
