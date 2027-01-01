import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../domain/game.dart';

part 'games_repository.g.dart';

class GamesRepository {
  GamesRepository(this._api);

  final ApiClient _api;

  Future<List<GameEntry>> list() => _api.get(
    '/games',
    // The games with no quiz come in a list of their own, which an older server does not send.
    parse: (j) => [
      for (final list in const ['boards', 'games'])
        for (final g in asJson(j)[list] as List<dynamic>? ?? const [])
          GameEntry.fromJson(g as Map<String, dynamic>),
    ],
  );
}

@Riverpod(keepAlive: true)
GamesRepository gamesRepository(Ref ref) => GamesRepository(ref.watch(apiClientProvider));

/// The games to show, in the server's order: those this build knows whose switch is on. Empty
/// while every switch is off, and for a server with no shelf.
@riverpod
Future<List<GameEntry>> games(Ref ref) async {
  ref.cacheFor(const Duration(minutes: 10));
  final on = {
    for (final g in GameKey.values)
      if (ref.watch(flagProvider(g.flag))) g,
  };
  if (on.isEmpty) return const [];
  try {
    final all = await ref.watch(gamesRepositoryProvider).list();
    return [
      for (final e in all)
        if (on.contains(e.game)) e,
    ];
  } on ApiHttpError catch (e) {
    if (e.statusCode == 404) return const [];
    rethrow;
  }
}
