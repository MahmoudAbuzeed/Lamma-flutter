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
}
