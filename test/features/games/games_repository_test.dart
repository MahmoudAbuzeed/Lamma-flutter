import 'package:flutter_test/flutter_test.dart';
import 'package:lamma/core/network/api_client.dart';
import 'package:lamma/features/boards/domain/board_models.dart';
import 'package:lamma/features/games/data/games_repository.dart';
import 'package:lamma/features/games/domain/game.dart';
import 'package:mocktail/mocktail.dart';

class _MockApi extends Mock implements ApiClient;

void main() {
  Future<List<GameEntry>> shelf(Map<String, dynamic> body) {
    final api = _MockApi();
    when(() => api.get<List<GameEntry>>('/games', parse: any(named: 'parse'))).thenAnswer(
      (i) async => (i.namedArguments[#parse] as List<GameEntry> Function(dynamic))(body),
    );
    return GamesRepository(api).list();
  }

  Map<String, dynamic> game(String key, {String? quizId}) => {
    'key': key,
    'mode': {'id': 'mode-$key', 'slug': key, 'name': key},
    'quizId': ?quizId,
    'solo': true,
    'room': true,
  };

  test('the games with no quiz come first, and have none', () async {
    final all = await shelf({
      'games': [game('where-is-it', quizId: 'q1')],
      'boards': [game('quick-eye'), game('memory-pairs')],
    });
    expect([for (final g in all) g.key], ['quick-eye', 'memory-pairs', 'where-is-it']);
    expect([for (final g in all) g.quizId], [null, null, 'q1']);
    expect(all.first.game?.board, BoardKind.quickEye);
  });

  test('a server from before them sends the others alone', () async {
    final all = await shelf({
      'games': [game('hidden-picture', quizId: 'q2')],
    });
    expect(all.single.game, GameKey.hiddenPicture);
    expect(all.single.game?.board, isNull);
  });

  test('an extra set is a pack of its own, or is asked for by its key', () async {
    final all = await shelf({
      'games': [
        {
          ...game('where-is-it', quizId: 'q1'),
          'sets': [
            {'key': 'egypt', 'name': 'Around Egypt', 'quizId': 'q9', 'itemCount': 42},
          ],
        },
      ],
      'boards': [
        {
          ...game('draw-and-guess'),
          'sets': [
            {'key': 'masri', 'name': 'Masri', 'itemCount': 80, 'solo': false},
          ],
        },
        game('quick-eye'),
      ],
    });
    final draw = all.first;
    final where = all.last;
    expect(all[1].sets, isEmpty);

    // Words to draw are for a room: there is nothing of them to play alone.
    expect(draw.setsFor(inRoom: true).single.key, 'masri');
    expect(draw.setsFor(inRoom: false), isEmpty);
    expect(draw.setOf(setKey: 'masri')?.name, 'Masri');
    expect(draw.setOf(quizId: 'q9'), isNull);
    expect(GameSet.roomPatch(draw, draw.sets.single), {'nextGameSet': 'masri'});
    expect(GameSet.roomPatch(draw, null), {'nextGameSet': null});

    expect(where.setOf(quizId: 'q9')?.key, 'egypt');
    expect(where.setOf(quizId: 'q1'), isNull, reason: 'the game as it is');
    expect(GameSet.roomPatch(where, where.sets.single), {'nextQuizId': 'q9'});
    expect(GameSet.roomPatch(where, null), {'nextQuizId': 'q1'});
  });
}
