import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/features/boards/domain/board_models.dart';

void main() {
  const rules = {
    'board': {'game': 'memory-pairs', 'target': 6, 'playSeconds': 25, 'resultSeconds': 3},
  };

  test('only a match whose rules name a board this build knows is one', () {
    expect(BoardView.ofRules(rules)?.kind, BoardKind.memory);
    expect(BoardView.ofRules(rules)?.target, 6);
    expect(BoardView.ofRules(const {}), isNull);
    expect(BoardView.ofRules(null), isNull);
    expect(
      BoardView.ofRules(const {
        'board': {'game': 'from-a-later-server', 'target': 1},
      }),
      isNull,
    );
  });

  test('each length is what the server plays it to', () {
    expect([for (final l in BoardLength.values) l.targetOf(BoardKind.quickEye)], [5, 10, 15]);
    expect([for (final l in BoardLength.values) l.targetOf(BoardKind.differences)], [2, 3, 5]);
    expect([for (final l in BoardLength.values) l.targetOf(BoardKind.memory)], [6, 8, 10]);
    expect([for (final l in BoardLength.values) l.targetOf(BoardKind.draw)], [4, 8, 12]);
    expect(BoardLength.fromWire(null), BoardLength.normal);
    expect(BoardLength.fromWire('LONG'), BoardLength.long);
  });

  group('Quick Eye', () {
    const phase = {
      'round': 0,
      'scores': {'a': 0, 'b': 0},
      'cards': [
        ['🐈', '⚽', '🍕'],
        ['🎈', '🐈', '🍉'],
      ],
    };

    test('a deal, then who had it and which picture it was', () {
      var b = const BoardView(kind: BoardKind.quickEye).onPhase(phase, ended: false);
      expect(b.isPlaying, isTrue);
      expect(sharedPicture(b.cards), '🐈');
      expect(b.winner, isNull);
      b = b.onPhase({
        ...phase,
        'scores': {'a': 1, 'b': 0},
        'shared': '🐈',
        'winner': 'a',
      }, ended: true);
      expect((b.winner, b.shared, b.scoreOf('a'), b.isPlaying), ('a', '🐈', 1, false));
      // The next deal knows nothing of the last one.
      b = b.onPhase({...phase, 'round': 1}, ended: false);
      expect((b.winner, b.shared, b.round), (null, null, 1));
    });

    test('a miss of somebody else counts for nothing here', () {
      final b = const BoardView(kind: BoardKind.quickEye)
          .onPhase(phase, ended: false)
          .onMove({'round': 0, 'userId': 'b', 'kind': 'miss'});
      expect((b.missedBy, b.misses, b.frozenUntil), ('b', 1, null));
    });
  });

  group('Spot the difference', () {
    const phase = {
      'round': 0,
      'photos': 3,
      'total': 5,
      'readyMs': 4000,
      'scores': {'a': 0, 'b': 0},
      'photo': {'id': 'fruit', 'width': 960, 'height': 640, 'alt': 'فاكهة', 'media': <dynamic>[]},
      'found': <dynamic>[],
    };

    test("a find is its finder's, once, and a late move is left out", () {
      var b = const BoardView(kind: BoardKind.differences).onPhase(phase, ended: false);
      const move = {
        'round': 0,
        'userId': 'b',
        'kind': 'found',
        'spot': {'spot': 2, 'x': 0.4, 'y': 0.5, 'r': 0.05, 'userId': 'b'},
        'scores': {'a': 0, 'b': 1},
      };
      b = b.onMove(move).onMove(move);
      expect(b.found.single.userId, 'b');
      expect(b.scoreOf('b'), 1);
      expect(b.onMove({...move, 'round': 3}).found, hasLength(1));
      expect(b.photo?.aspect, 1.5);
    });

    test('the next photo starts with nothing found', () {
      final b = const BoardView(kind: BoardKind.differences)
          .onPhase(phase, ended: false)
          .withFound(const DiffSpot(x: 0.1, y: 0.1, r: 0.05, spot: 0))
          .onPhase({...phase, 'round': 1}, ended: false);
      expect(b.found, isEmpty);
    });
  });

  group('Memory', () {
    const phase = {
      'round': 0,
      'turn': 'a',
      'scores': {'a': 0, 'b': 0},
      'cards': [
        <String, dynamic>{},
        <String, dynamic>{},
        {
          'face': {'kind': 'picture', 'art': '🦁', 'name': 'أسد'},
          'takenBy': 'b',
        },
        <String, dynamic>{},
      ],
    };

    test('a card has a face only once the server gives it one', () {
      var b = const BoardView(kind: BoardKind.memory).onPhase(phase, ended: false);
      expect(b.table[0].face, isNull);
      expect(b.table[2].face?.art, '🦁');
      // A pair that is taken is open for good: it is not a card of this turn.
      expect(b.open, isEmpty);
      b = b.onMove({
        'round': 0,
        'userId': 'a',
        'kind': 'open',
        'card': 1,
        'face': {'kind': 'clue', 'text': 'ليه رقبة طويلة'},
      });
      expect(b.open, [1]);
      expect(b.table[1].face?.text, 'ليه رقبة طويلة');
    });

    test('the two cards of a turn close, or stay with who found them', () {
      const face = MemoryFace(kind: 'picture', art: '🍕');
      final two = const BoardView(kind: BoardKind.memory)
          .onPhase(phase, ended: false)
          .withOpen(0, face)
          .withOpen(3, face);
      expect(two.open, [0, 3]);
      expect(two.settleOpen().table[0].face, isNull);
      expect(two.settleOpen(takenBy: 'me').table[3].takenBy, 'me');
      expect(two.settleOpen(takenBy: 'me').table[3].face, face);
      expect(two.withOpen(9, face), two);
    });
  });

  group('Draw and guess', () {
    const line = {
      'id': 1,
      'c': 1,
      'w': 1,
      'p': [10, 10, 20, 20],
    };
    Map<String, dynamic> phase({int round = 0, String drawer = 'a'}) => {
      'game': 'draw-and-guess',
      'round': round,
      'scores': {'a': 0, 'b': 0},
      'drawer': drawer,
      'turns': 6,
      'letters': [3, 4],
      'guessed': <String, dynamic>{},
    };
    final opened = const BoardView(kind: BoardKind.draw).onPhase(phase(), ended: false);

    test('the sheet grows by what is drawn, and a wipe empties it', () {
      var b = opened.onDrawn({
        'round': 0,
        'lines': [line],
      });
      b = b.onDrawn({
        'round': 0,
        'lines': [
          {
            ...line,
            'p': [30, 30],
          },
          {...line, 'id': 2},
        ],
      });
      expect(b.ink.lines.map((l) => l.points.length), [6, 4]);
      expect(b.onDrawn({'round': 0, 'undo': true}).ink.lines, hasLength(1));
      expect(b.onDrawn({'round': 0, 'clear': true}).ink.isEmpty, isTrue);
      // What belongs to another turn never lands on this one.
      expect(b.onDrawn({'round': 1, 'clear': true}), b);
    });

    test('the end of a turn keeps the drawing and its guesses; the next one starts clean', () {
      final b = opened
          .onDrawn({
            'round': 0,
            'lines': [line],
          })
          .onWord({'round': 0, 'word': 'قطة', 'canChange': true})
          .onMove({'round': 0, 'userId': 'b', 'kind': 'guess', 'text': 'كلب'})
          .onMove({
            'round': 0,
            'userId': 'b',
            'kind': 'guessed',
            'points': 3,
            'scores': {'a': 1, 'b': 3},
          });
      expect(b.word, 'قطة');
      expect(b.guesses.single, (userId: 'b', text: 'كلب'));
      expect(b.guessed, {'b': 3});
      expect(b.scores, {'a': 1, 'b': 3});
      final end = b.onPhase({
        ...phase(),
        'word': 'قطة',
        'guessed': {'b': 3},
      }, ended: true);
      expect(end.ink.lines, hasLength(1));
      expect(end.guesses, hasLength(1));
      final next = end.onPhase(phase(round: 1, drawer: 'b'), ended: false);
      expect(next.ink.isEmpty, isTrue);
      expect(next.word, isNull);
      expect(next.canChange, isFalse);
      expect(next.guesses, isEmpty);
      expect(next.guessed, isEmpty);
    });

    test('a phone that comes back gets the drawing as it is', () {
      final b = opened
          .onDrawn({
            'round': 0,
            'lines': [
              line,
              {...line, 'id': 2},
            ],
          })
          .onPhase({
            ...phase(),
            'lines': [line],
          }, ended: false);
      expect(b.ink.lines, hasLength(1));
    });
  });
}
