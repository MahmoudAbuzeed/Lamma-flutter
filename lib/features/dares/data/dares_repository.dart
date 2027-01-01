import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/network/api_client.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../domain/dare.dart';

part 'dares_repository.g.dart';

class DaresRepository {
  DaresRepository(this._api);

  final ApiClient _api;

  /// Keeps the round of a finished play for a day. The same play again is the same dare.
  Future<SentDare> create(String playId, {required bool board}) => _api.post(
    '/dares',
    data: {'playId': playId, 'kind': board ? 'board' : 'quiz'},
    retryable: true,
    parse: (j) => SentDare.fromJson(asJson(j)),
  );

  Future<Dare> get(String code) => _api.get('/dares/$code', parse: (j) => Dare.fromJson(asJson(j)));

  /// What I sent and what I answered this week, the latest first.
  Future<List<Dare>> mine() => _api.get(
    '/dares',
    parse: (j) => [
      for (final d in asJson(j)['items'] as List<dynamic>? ?? const [])
        Dare.fromJson(d as Map<String, dynamic>),
    ],
  );

  /// The quiz of a dare with the very questions it was made on.
  Future<QuizDetail> round(String code) =>
      _api.get('/dares/$code/round', parse: (j) => QuizDetail.fromJson(asJson(j)));

  /// Starts the game with no quiz a dare was made on, dealt as it was for its sender. Its moves
  /// and its end go where those of any such game go.
  Future<Map<String, dynamic>> play(String code) => _api.post('/dares/$code/plays', parse: asJson);
}

@Riverpod(keepAlive: true)
DaresRepository daresRepository(Ref ref) => DaresRepository(ref.watch(apiClientProvider));

@riverpod
Future<Dare> dare(Ref ref, String code) => ref.watch(daresRepositoryProvider).get(code);

/// Empty while the switch is off.
@riverpod
Future<List<Dare>> myDares(Ref ref) async {
  if (!ref.watch(flagProvider(FlagKeys.scoreDares))) return const [];
  ref.cacheFor(const Duration(minutes: 5));
  return await ref.watch(daresRepositoryProvider).mine();
}
