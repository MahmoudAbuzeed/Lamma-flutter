import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/game_event.dart';
import '../../../core/utils/cache_for.dart';
import '../domain/social_models.dart';

part 'social_repository.g.dart';

class SocialRepository {
  SocialRepository(this._api);

  final ApiClient _api;

  Future<List<Friend>> friends({String? q}) => _api.get(
    '/social/friends',
    query: {'q': q},
    parse: (j) => asJsonList(j).map(Friend.fromJson).toList(),
  );

  Future<FriendRequests> requests() =>
      _api.get('/social/requests', parse: (j) => FriendRequests.fromJson(asJson(j)));

  Future<void> sendRequest({String? username, String? userId}) => _api.post(
    '/social/requests',
    data: {'username': ?username, 'userId': ?userId},
    parse: (_) {},
  );

  Future<void> accept(String id) => _api.post('/social/requests/$id/accept', parse: (_) {});

  Future<void> decline(String id) => _api.post('/social/requests/$id/decline', parse: (_) {});

  Future<void> unfriend(String userId) => _api.delete('/social/friends/$userId', parse: (_) {});

  Future<void> block(String userId) => _api.post('/social/block/$userId', parse: (_) {});

  Future<void> unblock(String userId) => _api.delete('/social/block/$userId', parse: (_) {});

  /// The people I blocked, newest first (`GET /social/blocked`).
  Future<List<Friend>> blocked() =>
      _api.get('/social/blocked', parse: (j) => asJsonList(j).map(Friend.fromJson).toList());

  Future<List<Friend>> search(String q) => _api.get(
    '/social/users',
    query: {'q': q},
    parse: (j) => asJsonList(j).map(Friend.fromJson).toList(),
  );

  Future<Map<String, Presence>> presence(List<String> ids) => _api.get(
    '/social/presence',
    query: {'ids': ids.join(',')},
    parse: (j) =>
        asJson(j).map((k, v) => MapEntry(k, Presence.fromJson(v as Map<String, dynamic>))),
  );

  Future<Map<String, dynamic>> createInviteLink() =>
      _api.post('/social/invite-link', parse: asJson);

  Future<Map<String, dynamic>> acceptInviteLink(String code) =>
      _api.post('/social/invite-link/$code/accept', parse: asJson);
}

@Riverpod(keepAlive: true)
SocialRepository socialRepository(Ref ref) => SocialRepository(ref.watch(apiClientProvider));

/// Bumped on friend socket events so lists refetch.
@Riverpod(keepAlive: true)
class SocialVersion extends _$SocialVersion {
  @override
  int build() {
    final socket = ref.watch(gameSocketProvider);
    if (socket != null) {
      final sub = socket.events.listen((e) {
        if (e is SocialFriendRequestEvent || e is SocialFriendAcceptedEvent) bump();
      });
      ref.onDispose(sub.cancel);
    }
    return 0;
  }

  void bump() => state++;
}

@riverpod
Future<List<Friend>> friends(Ref ref) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(socialVersionProvider);
  return ref.watch(socialRepositoryProvider).friends();
}

/// Friends filtered by name or @username on the server (`GET /social/friends?q=`).
@riverpod
Future<List<Friend>> friendsSearch(Ref ref, String q) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(socialVersionProvider);
  return ref.watch(socialRepositoryProvider).friends(q: q);
}

@riverpod
Future<FriendRequests> friendRequests(Ref ref) {
  ref
    ..cacheFor(const Duration(seconds: 30))
    ..watch(socialVersionProvider);
  return ref.watch(socialRepositoryProvider).requests();
}

@riverpod
Future<List<Friend>> userSearch(Ref ref, String q) {
  if (q.trim().length < 2) return Future.value(const []);
  return ref.watch(socialRepositoryProvider).search(q.trim());
}

/// The people the signed-in player blocked. Read again for each account; a
/// failed read is no one, so play is never held up by it.
@Riverpod(keepAlive: true)
class BlockedUsers extends _$BlockedUsers {
  @override
  Future<List<Friend>> build() async {
    final id = ref.watch(authControllerProvider.select((s) => s.user?.id));
    if (id == null) return const [];
    try {
      return await ref.watch(socialRepositoryProvider).blocked();
    } on ApiException {
      return const [];
    }
  }

  /// Blocks [user]: they drop out of my calls at once, and the server keeps
  /// the two of us out of each other's rooms from now on.
  Future<void> block(Friend user) async {
    await ref.read(socialRepositoryProvider).block(user.id);
    final now = state.value ?? const <Friend>[];
    state = AsyncData([user, ...now.where((f) => f.id != user.id)]);
  }

  Future<void> unblock(String userId) async {
    await ref.read(socialRepositoryProvider).unblock(userId);
    final now = state.value ?? const <Friend>[];
    state = AsyncData([...now.where((f) => f.id != userId)]);
  }
}

/// Ids of [blockedUsersProvider], empty until it is read.
@Riverpod(keepAlive: true)
Set<String> blockedIds(Ref ref) => {
  for (final f in ref.watch(blockedUsersProvider).value ?? const <Friend>[]) f.id,
};
