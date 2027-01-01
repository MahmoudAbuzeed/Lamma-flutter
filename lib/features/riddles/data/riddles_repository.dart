import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../domain/riddles.dart';

part 'riddles_repository.g.dart';

class RiddlesRepository {
  RiddlesRepository(this._api);

  final ApiClient _api;

  Future<RiddleMonth> month() => _api.get(
    '/riddles',
    parse: (j) {
      final month = RiddleMonth.fromJson(asJson(j));
      final server = month.season?.serverNow ?? 0;
      if (server == 0) return month;
      return month.copyWith(
        skew: DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(server)),
      );
    },
  );

  Future<Riddle> night(int night) =>
      _api.get('/riddles/$night', parse: (j) => Riddle.fromJson(asJson(j)));

  /// The one answer to a night. Sent again after a lost reply, the server gives back what the
  /// first one got, so it is safe to retry.
  Future<RiddleResult> answer(int night, Map<String, dynamic> payload, {int? latencyMs}) =>
      _api.post(
        '/riddles/$night/answer',
        data: {'payload': payload, 'latencyMs': ?latencyMs},
        retryable: true,
        parse: (j) => RiddleResult.fromJson(asJson(j)),
      );

  /// The month's table: the player and their friends, or everyone who keeps a pinned room.
  Future<List<RiddleRow>> table({String? roomId}) => _api.get(
    '/riddles/table',
    query: {'roomId': ?roomId},
    parse: (j) => [
      for (final r in asJson(j)['rows'] as List<dynamic>? ?? const [])
        RiddleRow.fromJson(r as Map<String, dynamic>),
    ],
  );
}

@Riverpod(keepAlive: true)
RiddlesRepository riddlesRepository(Ref ref) => RiddlesRepository(ref.watch(apiClientProvider));

/// The month of riddles, or null while there is none: the switch is off, the server has no
/// season now, or it has never heard of one. Read again when the next night opens.
@riverpod
Future<RiddleMonth?> riddleMonth(Ref ref) async {
  if (!ref.watch(flagProvider(FlagKeys.ramadanNights))) return null;
  ref.cacheFor(const Duration(minutes: 10));
  final RiddleMonth month;
  try {
    month = await ref.watch(riddlesRepositoryProvider).month();
  } on ApiHttpError catch (e) {
    if (e.statusCode == 404) return null;
    rethrow;
  }
  final season = month.season;
  if (season == null) return null;
  if (season.nextOpensAt case final next?) {
    final wait = month.onThisPhone(next).difference(DateTime.now()) + const Duration(seconds: 1);
    if (!wait.isNegative) {
      final timer = Timer(wait, ref.invalidateSelf);
      ref.onDispose(timer.cancel);
    }
  }
  return month;
}

@riverpod
Future<Riddle> riddle(Ref ref, int night) => ref.watch(riddlesRepositoryProvider).night(night);

@riverpod
Future<List<RiddleRow>> riddleTable(Ref ref, {String? roomId}) =>
    ref.watch(riddlesRepositoryProvider).table(roomId: roomId);
