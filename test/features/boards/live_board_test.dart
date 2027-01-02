import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/flags/feature_flags.dart';
import 'package:lamma/core/media/picture_cache.dart';
import 'package:lamma/core/providers/core_providers.dart';
import 'package:lamma/core/socket/ack.dart';
import 'package:lamma/features/boards/presentation/differences_board.dart';
import 'package:lamma/features/boards/presentation/ink_canvas.dart';
import 'package:lamma/features/boards/presentation/live_board.dart';
import 'package:lamma/features/boards/presentation/memory_board.dart';
import 'package:lamma/features/boards/presentation/quick_eye_board.dart';
import 'package:lamma/features/call/data/call_controller.dart';
import 'package:lamma/features/match/presentation/live_match_screen.dart';
import 'package:lamma/features/rooms/data/room_controller.dart';
import 'package:lamma/features/rooms/domain/room_models.dart';
import 'package:lamma/shared/widgets/widgets.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/pump_screen.dart';

class _Room extends RoomController {
  @override
  RoomSession build(String roomId) => const RoomSession(
    status: RoomStatus.joined,
    state: RoomState(
      room: Room(id: 'r1', code: '123456'),
      me: {'role': 'HOST'},
    ),
  );

  @override
  Future<bool> join({String? code, String? inviteCode}) async => true;
}

class _Call extends CallController {
  @override
  CallState build(String roomId) => const CallState();
}

class _NoPictures extends PictureCache {
  const _NoPictures();

  @override
  Future<void> warm(Iterable<String> links) async {}
}

const _cards = [
  ['🍉', '🍌', '🍋'],
  ['🐬', '🍌', '🎈'],
];

Map<String, dynamic> _photo() => {
  'id': 'p',
  'width': 960,
  'height': 640,
  'alt': 'A table',
  'media': [
    for (final id in const ['a', 'b'])
      {
        'id': id,
        'assetId': id,
        'kind': 'image',
        'status': 'READY',
        'url': 'https://t/$id.webp',
        'variants': {'800': 'https://t/$id.webp'},
        'attribution': 'W. Carter, CC BY 4.0, edited',
      },
  ],
};

void main() {
  late FakeGameSocket socket;
  var seq = 0;

  setUp(() {
    socket = FakeGameSocket();
    seq = 0;
  });
  tearDown(() => socket.closeEvents());

  void phase(String name, Map<String, dynamic> board, {int phaseSeq = 2}) =>
      socket.push('match:phase', {
        'matchId': 'm1',
        'seq': ++seq,
        'phase': name,
        'phaseSeq': phaseSeq,
        'itemIdx': -1,
        'endsAt': DateTime.now().millisecondsSinceEpoch + 30000,
        'board': {
          'round': 0,
          'scores': {'u1': 0, 'u2': 0, 'u3': 0},
          ...board,
        },
      });

  void move(Map<String, dynamic> data) =>
      socket.push('match:board_move', {'matchId': 'm1', 'seq': ++seq, 'round': 0, ...data});

  Future<void> open(WidgetTester tester, String game, {int target = 10, Locale locale = en}) async {
    await pumpScreen(
      tester,
      const LiveMatchScreen(matchId: 'm1', roomId: 'r1'),
      socket: socket,
      locale: locale,
      overrides: [
        roomControllerProvider('r1').overrideWith(_Room.new),
        callControllerProvider('r1').overrideWith(_Call.new),
        pictureCacheProvider.overrideWithValue(const _NoPictures()),
        flagProvider(FlagKeys.reactions).overrideWithValue(true),
      ],
    );
    socket.push('match:started', {
      'matchId': 'm1',
      'quiz': null,
      'mode': {'id': game, 'slug': game, 'name': game},
      'itemCount': 0,
      'itemTimeMs': 30000,
      'rules': {
        'board': {'game': game, 'target': target, 'playSeconds': 30, 'resultSeconds': 2},
      },
      'players': [
        {'userId': 'u1', 'name': 'Mona'},
        {'userId': 'u2', 'name': 'Omar'},
        {'userId': 'u3', 'name': 'Sara'},
      ],
    });
    await settle(tester);
  }

  Iterable<Map<String, dynamic>> moves() => socket.payloadsOf('match:board_move');

  group('Quick Eye', () {
    testWidgets('a tap names the picture, and the round is the server’s to give', (tester) async {
      await open(tester, 'quick-eye');
      phase('BOARD_PLAY', {'cards': _cards});
      await settle(tester);
      expect(find.byType(QuickEyeBoard), findsOneWidget);
      socket.acks['match:board_move'] = (_) => const AckOk({'ok': true, 'status': 'right'});
      await tester.tap(find.bySemanticsLabel('🍌').first);
      await settle(tester);
      expect(moves().single, {'matchId': 'm1', 'round': 0, 'symbol': '🍌'});
      // Nobody is given the point before the server says who was first.
      expect(tester.widget<QuickEyeBoard>(find.byType(QuickEyeBoard)).shared, isNull);

      phase('BOARD_RESULT', {
        'cards': _cards,
        'shared': '🍌',
        'winner': 'u2',
        'scores': {'u1': 0, 'u2': 1, 'u3': 0},
      }, phaseSeq: 3);
      await settle(tester);
      expect(tester.widget<QuickEyeBoard>(find.byType(QuickEyeBoard)).shared, '🍌');
      expect(find.textContaining('Omar'), findsWidgets);
      // The board is over: a tap sends nothing.
      await tester.tap(find.bySemanticsLabel('🍉').first, warnIfMissed: false);
      await settle(tester);
      expect(moves(), hasLength(1));
    });

    testWidgets('a wrong tap freezes this player only, for as long as the server says', (
      tester,
    ) async {
      await open(tester, 'quick-eye');
      phase('BOARD_PLAY', {'cards': _cards});
      await settle(tester);
      // Somebody else missing stops nobody here.
      move({'kind': 'miss', 'userId': 'u2', 'freezeMs': 2000});
      await settle(tester);
      socket.acks['match:board_move'] = (_) =>
          const AckOk({'ok': true, 'status': 'wrong', 'freezeMs': 60000});
      await tester.tap(find.bySemanticsLabel('🍉').first);
      await settle(tester);
      expect(moves(), hasLength(1));
      expect(tester.widget<QuickEyeBoard>(find.byType(QuickEyeBoard)).missed, '🍉');
      await tester.tap(find.bySemanticsLabel('🍌').first, warnIfMissed: false);
      await settle(tester);
      expect(moves(), hasLength(1));
      // The wait counts down on its own timer, which goes with the screen.
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Spot the difference', () {
    testWidgets('a tap sends the place, and a change found belongs to who found it', (
      tester,
    ) async {
      await open(tester, 'spot-the-difference', target: 3);
      phase('BOARD_PLAY', {'photo': _photo(), 'photos': 3, 'total': 5, 'found': <dynamic>[]});
      await settle(tester);
      final pane = find.byKey(const ValueKey('diff-1'));
      final box = tester.getRect(pane);
      await tester.tapAt(box.topLeft + Offset(box.width * 0.25, box.height * 0.5));
      await tester.pump(const Duration(milliseconds: 400));
      final sent = moves().single;
      expect(sent['round'], 0);
      expect(sent['x'] as double, closeTo(0.25, 0.01));
      expect(sent['y'] as double, closeTo(0.5, 0.01));

      move({
        'kind': 'found',
        'userId': 'u2',
        'spot': {'spot': 1, 'x': 0.25, 'y': 0.5, 'r': 0.05, 'userId': 'u2'},
        'scores': {'u1': 0, 'u2': 1, 'u3': 0},
      });
      await settle(tester);
      final board = tester.widget<DifferencesBoard>(find.byType(DifferencesBoard));
      expect(board.found.single.userId, 'u2');
      expect(find.text('4 differences left'), findsOneWidget);
      // The credit is on screen with the photos, as the licence asks.
      expect(
        tester.widget<MediaCredit>(find.byType(MediaCredit)).credit,
        'W. Carter, CC BY 4.0, edited',
      );
    });

    testWidgets('the photos are covered for everybody until the time starts', (tester) async {
      await open(tester, 'spot-the-difference', target: 3);
      socket.push('match:phase', {
        'matchId': 'm1',
        'seq': ++seq,
        'phase': 'BOARD_PLAY',
        'phaseSeq': 2,
        'itemIdx': -1,
        // Four seconds of cover, then the thirty of play.
        'endsAt': DateTime.now().millisecondsSinceEpoch + 34000,
        'board': {
          'round': 0,
          'scores': <String, int>{},
          'photo': _photo(),
          'photos': 3,
          'total': 5,
          'found': <dynamic>[],
          'readyMs': 4000,
        },
      });
      await settle(tester);
      expect(tester.widget<DifferencesBoard>(find.byType(DifferencesBoard)).covered, isTrue);
      await tester.tap(find.byKey(const ValueKey('diff-0')), warnIfMissed: false);
      await settle(tester);
      expect(moves(), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  });

  group('Memory', () {
    Map<String, dynamic> table({String turn = 'u1'}) => {
      'cards': [for (var i = 0; i < 12; i++) <String, dynamic>{}],
      'turn': turn,
    };

    testWidgets('a card is turned over by its place, and shows what the server sends', (
      tester,
    ) async {
      await open(tester, 'memory-pairs', target: 6);
      phase('BOARD_PLAY', table());
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('memory-4')));
      await settle(tester);
      expect(moves().single, {'matchId': 'm1', 'round': 0, 'card': 4});
      // What is under it is not known here until it is open for everyone.
      expect(tester.widget<MemoryBoard>(find.byType(MemoryBoard)).table[4].face, isNull);
      move({
        'kind': 'open',
        'userId': 'u1',
        'card': 4,
        'face': {'kind': 'clue', 'text': 'Yellow and bent'},
      });
      await settle(tester);
      expect(find.text('Yellow and bent'), findsOneWidget);
    });

    testWidgets('only the player whose turn it is can turn one over', (tester) async {
      await open(tester, 'memory-pairs', target: 6);
      phase('BOARD_PLAY', table(turn: 'u2'));
      await settle(tester);
      expect(find.textContaining('Omar'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('memory-4')), warnIfMissed: false);
      await settle(tester);
      expect(moves(), isEmpty);
    });
  });

  group('Draw and guess', () {
    Map<String, dynamic> turn({String drawer = 'u2', Map<String, int> guessed = const {}}) => {
      'drawer': drawer,
      'turns': 6,
      'letters': [3],
      'guessed': guessed,
    };
    void word(String text, {bool canChange = false}) => socket.push('match:draw_word', {
      'matchId': 'm1',
      'seq': ++seq,
      'round': 0,
      'word': text,
      'canChange': canChange,
    });
    const line = {
      'id': 1,
      'c': 0,
      'w': 1,
      'p': [100, 100, 500, 500],
    };

    testWidgets('a guess is sent, and one that is close stays to be fixed', (tester) async {
      await open(tester, 'draw-and-guess', target: 4);
      phase('BOARD_PLAY', turn());
      await settle(tester);
      expect(find.textContaining('Omar'), findsWidgets);
      expect(find.bySemanticsLabel(RegExp('3 letters')), findsOneWidget);
      socket.acks['match:board_move'] = (_) => const AckOk({'ok': true, 'status': 'close'});
      await tester.enterText(find.byType(TextField), 'caat');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      expect(moves().single, {'matchId': 'm1', 'round': 0, 'text': 'caat'});
      expect(find.text('So close!'), findsWidgets);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'caat');

      socket.acks['match:board_move'] = (_) => const AckOk({'ok': true, 'status': 'right'});
      await tester.enterText(find.byType(TextField), 'cat');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      move({
        'userId': 'u1',
        'kind': 'guessed',
        'points': 3,
        'scores': {'u1': 3, 'u2': 1, 'u3': 0},
      });
      word('Cat');
      await settle(tester);
      // Whoever has it types no more, and reads what it was.
      expect(find.byType(TextField), findsNothing);
      expect(find.text('You got it! Cat'), findsOneWidget);
    });

    for (final (code, line) in const [
      ('NOT_READY', "You're offline"),
      ('TIMEOUT', "You're offline"),
      ('RATE_LIMITED', 'Slow down'),
    ]) {
      testWidgets('a guess that did not go out says why and stays ($code)', (tester) async {
        await open(tester, 'draw-and-guess', target: 4);
        phase('BOARD_PLAY', turn());
        await settle(tester);
        socket.acks['match:board_move'] = (_) => AckErr(code: code, message: '');
        await tester.enterText(find.byType(TextField), 'cat');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await settle(tester);
        expect(find.textContaining(line), findsOneWidget);
        expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'cat');
      });
    }

    testWidgets('the next guess can be typed while one is on its way', (tester) async {
      await open(tester, 'draw-and-guess', target: 4);
      phase('BOARD_PLAY', turn());
      await settle(tester);
      final answers = [for (var i = 0; i < 2; i++) Completer<Ack<Map<String, dynamic>>>()];
      var sent = 0;
      socket.slowAcks['match:board_move'] = (_) => answers[sent++].future;
      String typed() => tester.widget<TextField>(find.byType(TextField)).controller!.text;

      await tester.showKeyboard(find.byType(TextField));
      await tester.enterText(find.byType(TextField), 'dog');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(tester.testTextInput.isVisible, isTrue, reason: 'the keyboard stays');
      await tester.enterText(find.byType(TextField), 'cat');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pump();
      expect(sent, 1, reason: 'one at a time');

      answers[0].complete(const AckOk({'ok': true, 'status': 'wrong'}));
      await settle(tester);
      expect(typed(), 'cat', reason: 'the answer to one guess does not wipe the next');
      expect([for (final m in moves()) m['text']], ['dog', 'cat']);
      answers[1].complete(const AckOk({'ok': true, 'status': 'wrong'}));
      await settle(tester);
      expect(typed(), isEmpty);
    });

    testWidgets('a guess for a drawing that is over says nothing', (tester) async {
      await open(tester, 'draw-and-guess', target: 4);
      phase('BOARD_PLAY', turn());
      await settle(tester);
      for (final status in const ['late', 'not_player', 'not_your_turn', 'not_allowed']) {
        socket.acks['match:board_move'] = (_) => AckOk({'ok': true, 'status': status});
        await tester.enterText(find.byType(TextField), 'cat');
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await settle(tester);
        expect(find.byType(SnackBar), findsNothing, reason: status);
      }
    });

    testWidgets('what the others draw and guess is on screen, and can be reported', (tester) async {
      await open(tester, 'draw-and-guess', target: 4);
      phase('BOARD_PLAY', turn());
      await settle(tester);
      expect(find.byTooltip('Report this drawing'), findsNothing);
      socket.push('match:drawn', {
        'matchId': 'm1',
        'seq': ++seq,
        'round': 0,
        'lines': [line],
      });
      move({'userId': 'u3', 'kind': 'guess', 'text': 'dog'});
      await settle(tester);
      expect(tester.widget<InkPaper>(find.byType(InkPaper)).sheet.lines, hasLength(1));
      expect(find.textContaining('dog', findRichText: true), findsOneWidget);
      await tester.tap(find.byTooltip('Report this drawing'));
      await settle(tester);
      expect(find.text('Report'), findsWidgets);
    });

    testWidgets('the player who draws sees the word and sends the lines', (tester) async {
      await open(tester, 'draw-and-guess', target: 4);
      phase('BOARD_PLAY', turn(drawer: 'u1'));
      word('Cat', canChange: true);
      await settle(tester);
      expect(find.text('Draw: Cat'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      socket.acks['match:draw_turn'] = (_) => const AckOk({'ok': true, 'status': 'ok'});
      await tester.tap(find.byKey(const ValueKey('draw-change')));
      await settle(tester);
      expect(socket.payloadsOf('match:draw_turn').single, {
        'matchId': 'm1',
        'round': 0,
        'action': 'change',
      });
      word('Dog');
      await settle(tester);
      expect(find.byKey(const ValueKey('draw-change')), findsNothing);

      socket.acks['match:draw'] = (_) => const AckOk({'ok': true, 'status': 'ok'});
      final pad = tester.getRect(find.byType(InkPad));
      final finger = await tester.startGesture(pad.topLeft + const Offset(20, 20));
      await finger.moveBy(const Offset(40, 40));
      await finger.moveBy(const Offset(40, 0));
      await finger.up();
      await settle(tester);
      await tester.pump(const Duration(milliseconds: 400));
      final ops = socket.payloadsOf('match:draw').toList();
      expect(ops, isNotEmpty);
      expect(ops.first['round'], 0);
      final points = [
        for (final op in ops)
          for (final l in op['lines'] as List<dynamic>) ...(l as Map)['p'] as List<dynamic>,
      ];
      expect(points, hasLength(6));
      await tester.tap(find.byTooltip('Undo a line'));
      await tester.pump(const Duration(milliseconds: 400));
      expect(socket.payloadsOf('match:draw').last['undo'], isTrue);
      expect(tester.widget<InkPad>(find.byType(InkPad)).sheet.isEmpty, isTrue);
      await tester.pumpWidget(const SizedBox());
    });
  });

  testWidgets('a phone that comes back is shown the board in play', (tester) async {
    socket.acks['match:resync'] = (_) => AckOk({
      'ok': true,
      'snapshot': {
        'matchId': 'm1',
        'status': 'RUNNING',
        'seq': 40,
        'phase': 'BOARD_PLAY',
        'phaseSeq': 9,
        'itemIdx': -1,
        'endsAt': DateTime.now().millisecondsSinceEpoch + 20000,
        'mode': {'id': 'quick-eye', 'slug': 'quick-eye', 'name': 'Quick Eye'},
        'rules': {
          'board': {'game': 'quick-eye', 'target': 10},
        },
        'players': [
          {'userId': 'u1', 'name': 'Mona'},
          {'userId': 'u2', 'name': 'Omar'},
        ],
        'board': {
          'round': 6,
          'scores': {'u1': 4, 'u2': 2},
          'cards': _cards,
        },
      },
    });
    await pumpScreen(
      tester,
      const LiveMatchScreen(matchId: 'm1', roomId: 'r1'),
      socket: socket,
      overrides: [
        roomControllerProvider('r1').overrideWith(_Room.new),
        callControllerProvider('r1').overrideWith(_Call.new),
        flagProvider(FlagKeys.reactions).overrideWithValue(true),
      ],
    );
    await settle(tester);
    final board = tester.widget<LiveBoard>(find.byType(LiveBoard)).m;
    expect(board.board?.round, 6);
    expect(board.standingOf('u1')?.score, 4);
    expect(find.byType(QuickEyeBoard), findsOneWidget);
  });

  for (final locale in [en, arEG]) {
    testWidgets('players with the same points share a place at the end ($locale)', (tester) async {
      await open(tester, 'memory-pairs', target: 6, locale: locale);
      socket.push('match:podium', {
        'matchId': 'm1',
        'seq': ++seq,
        'standings': [
          {'userId': 'u1', 'name': 'Mona', 'score': 4, 'rank': 1},
          {'userId': 'u2', 'name': 'Omar', 'score': 1, 'rank': 2},
          {'userId': 'u3', 'name': 'Sara', 'score': 1, 'rank': 2},
        ],
      });
      phase('PODIUM', const {}, phaseSeq: 9);
      await settle(tester);
      expect(find.byType(LiveBoard), findsNothing);
      final medals = [
        for (final e in tester.widgetList<LammaEmoji>(find.byType(LammaEmoji))) e.emoji,
      ];
      expect(medals.where((m) => m == '🥇'), hasLength(1));
      expect(medals.where((m) => m == '🥈'), hasLength(2));
      expect(medals, isNot(contains('🥉')));
      expect(tester.takeException(), isNull);
    });
  }
}
