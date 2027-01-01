import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../domain/board_models.dart';

part 'boards_repository.g.dart';

/// Games with no quiz, played alone (`/boards`, contracts 0.45.0).
class BoardsRepository {
  BoardsRepository(this._api);

  final ApiClient _api;

  Future<Map<String, dynamic>> start(BoardKind game) =>
      _api.post('/boards/${game.wire}/plays', parse: asJson);

  /// A tap on a photo, a card turned over, or `{ready: true}` once both photos are on screen.
  Future<Map<String, dynamic>> move(String playId, Map<String, dynamic> move) =>
      _api.post('/boards/plays/$playId/move', data: move, parse: asJson);

  Future<BoardResult> finish(String playId, {List<EyeTap>? taps}) => _api.post(
    '/boards/plays/$playId/finish',
    data: {
      if (taps != null)
        'taps': [
          for (final t in taps) {'symbol': t.symbol, 'at': t.at},
        ],
    },
    parse: (j) => BoardResult.fromJson(asJson(j)),
  );
}

@Riverpod(keepAlive: true)
BoardsRepository boardsRepository(Ref ref) => BoardsRepository(ref.watch(apiClientProvider));
