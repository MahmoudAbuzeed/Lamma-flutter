import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../../core/utils/cache_for.dart';
import '../domain/head_to_head.dart';

part 'head_to_head_repository.g.dart';

/// The record between me and another player (`/social/head-to-head`, handoff 12.2).
class HeadToHeadRepository {
  HeadToHeadRepository(this._api);

  final ApiClient _api;

  Future<HeadToHead> get(String userId) =>
      _api.get('/social/head-to-head/$userId', parse: (j) => HeadToHead.fromJson(asJson(j)));

  /// Everyone I have a record with, the latest opponent first.
  Future<List<HeadToHead>> list() => _api.get('/social/head-to-head', parse: _items);

  Future<Paged<HeadToHeadGame>> games(String userId, {String? cursor}) => _api.get(
    '/social/head-to-head/$userId/games',
    query: {'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), HeadToHeadGame.fromJson),
  );

  /// My yes to a reset: it waits for the other player's, or completes theirs.
  Future<HeadToHead> agreeToReset(String userId) =>
      _api.post('/social/head-to-head/$userId/reset', parse: _pair);

  /// Takes my request back, or declines theirs.
  Future<HeadToHead> dropReset(String userId) =>
      _api.delete('/social/head-to-head/$userId/reset', parse: _pair);

  static List<HeadToHead> _items(dynamic j) =>
      asJsonList(asJson(j)['items']).map(HeadToHead.fromJson).toList();

  static HeadToHead _pair(dynamic j) =>
      HeadToHead.fromJson(asJson(j)['headToHead'] as Map<String, dynamic>);
}

@Riverpod(keepAlive: true)
HeadToHeadRepository headToHeadRepository(Ref ref) =>
    HeadToHeadRepository(ref.watch(apiClientProvider));

/// Bumped when a reset is asked, answered or taken back, by me or over the
/// socket, so the list and an open games page read again.
@Riverpod(keepAlive: true)
class HeadToHeadVersion extends _$HeadToHeadVersion {
  @override
  int build() {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.events.listen((e) {
        if (e is HeadToHeadResetEvent) state++;
      });
      ref.onDispose(sub.cancel);
    }
    return 0;
  }

  void bump() => state++;
}

@riverpod
Future<List<HeadToHead>> headToHeadList(Ref ref) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(headToHeadVersionProvider);
  return ref.watch(headToHeadRepositoryProvider).list();
}

/// My record against one player. A match that ends sends no event, so it is
/// read again whenever a screen opens it; a reset arrives over the socket
/// with the record as I now see it.
@riverpod
class HeadToHeadWith extends _$HeadToHeadWith {
  @override
  Future<HeadToHead> build(String userId) {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.events.listen((e) {
        if (e is! HeadToHeadResetEvent || e.userId != userId) return;
        final pair = e.headToHead;
        if (pair != null) state = AsyncData(HeadToHead.fromJson(pair));
      });
      ref.onDispose(sub.cancel);
    }
    return ref.watch(headToHeadRepositoryProvider).get(userId);
  }

  /// Asks for a reset, or agrees to the one the other player asked for.
  Future<HeadToHead> agree() => _set(ref.read(headToHeadRepositoryProvider).agreeToReset(userId));

  /// Takes my request back, or says no to theirs.
  Future<HeadToHead> drop() => _set(ref.read(headToHeadRepositoryProvider).dropReset(userId));

  Future<HeadToHead> _set(Future<HeadToHead> call) async {
    final next = await call;
    if (!ref.mounted) return next;
    state = AsyncData(next);
    ref.read(headToHeadVersionProvider.notifier).bump();
    return next;
  }
}
