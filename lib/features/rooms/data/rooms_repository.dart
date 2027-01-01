import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../match/domain/match_models.dart';
import '../../nearby/data/nearby_memory.dart';
import '../domain/room_models.dart';

part 'rooms_repository.g.dart';

class RoomsRepository {
  RoomsRepository(this._api, {this.onCreated});

  final ApiClient _api;

  /// Told the id of every room made here: only this phone may put it on the air (nearby rooms).
  final void Function(String roomId)? onCreated;

  Future<RoomState> create({
    String? title,
    String? lang,
    String? visibility,
    Map<String, dynamic>? settings,
  }) async {
    final state = await _api.post(
      '/rooms',
      data: {
        if (title != null && title.isNotEmpty) 'title': title,
        'lang': ?lang,
        'visibility': ?visibility,
        'settings': ?settings,
      },
      parse: (j) => RoomState.fromJson(asJson(j)),
    );
    onCreated?.call(state.room.id);
    return state;
  }

  Future<List<RoomSummary>> mine() => _api.get(
    '/rooms/mine',
    parse: (j) => (j is List ? j : (asJson(j)['items'] as List<dynamic>))
        .map((e) => RoomSummary.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<Paged<RoomSummary>> public({String? lang, String? cursor}) => _api.get(
    '/rooms/public',
    query: {'lang': lang, 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), RoomSummary.fromJson),
  );

  /// Public rooms and listed private ones, with what this player can do about each
  /// (flag `room_lobby`).
  Future<Paged<LobbyRoom>> lobby({String? lang, String? cursor}) => _api.get(
    '/rooms/lobby',
    query: {'lang': lang, 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), LobbyRoom.fromJson),
  );

  /// Asks a private room's host to let this player in; asking again returns the same request.
  Future<void> requestJoin(String roomId) => _api.post('/rooms/$roomId/requests', parse: (_) {});

  Future<void> cancelJoinRequest(String roomId) =>
      _api.delete('/rooms/$roomId/requests/mine', parse: (_) {});

  /// The host's waiting list, oldest first.
  Future<List<JoinRequest>> joinRequests(String roomId) => _api.get(
    '/rooms/$roomId/requests',
    parse: (j) => (asJson(j)['items'] as List<dynamic>? ?? const [])
        .map((e) => JoinRequest.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<void> decideJoinRequest(String roomId, String requestId, {required bool approve}) => _api
      .post('/rooms/$roomId/requests/$requestId/${approve ? 'approve' : 'reject'}', parse: (_) {});

  Future<RoomState> byCode(String code) =>
      _api.get('/rooms/code/$code', parse: (j) => RoomState.fromJson(asJson(j)));

  Future<RoomState> get(String id) =>
      _api.get('/rooms/$id', parse: (j) => RoomState.fromJson(asJson(j)));

  Future<RoomInvite> invite(String id, {String? toUserId}) => _api.post(
    '/rooms/$id/invites',
    data: {'toUserId': ?toUserId},
    parse: (j) => RoomInvite.fromJson(asJson(j)),
  );

  Future<InviteInfo> inviteInfo(String code) =>
      _api.get('/invites/$code', parse: (j) => InviteInfo.fromJson(asJson(j)));

  /// Keeps the room when everyone leaves, under [title]; its host becomes its owner.
  Future<RoomState> pin(String id, {required String title}) => _api.post(
    '/rooms/$id/pin',
    data: {'title': title},
    parse: (j) => RoomState.fromJson(asJson(j)),
  );

  /// The owner lets a pinned room go. True when nobody was in it, so it closed at once.
  Future<bool> unpin(String id) =>
      _api.delete('/rooms/$id/pin', parse: (j) => asJson(j)['closed'] == true);

  /// Takes someone else's pinned room off my home.
  Future<void> forget(String id) => _api.delete('/rooms/$id/pin/mine', parse: (_) {});

  /// The name as the server saved it.
  Future<String?> rename(String id, String title) =>
      _api.patch('/rooms/$id', data: {'title': title}, parse: (j) => asJson(j)['title'] as String?);

  /// Tells the pinned room's players who are not in it that I am.
  Future<RoomCall> call(String id) =>
      _api.post('/rooms/$id/call', parse: (j) => RoomCall.fromJson(asJson(j)));

  Future<void> close(String id) => _api.post('/rooms/$id/close', parse: (_) {});

  Future<MatchSnapshot> match(String matchId) =>
      _api.get('/matches/$matchId', parse: (j) => MatchSnapshot.fromWire(asJson(j)));

  Future<LiveKitGrant> livekitToken(String roomId) =>
      _api.post('/rooms/$roomId/livekit/token', parse: (j) => LiveKitGrant.fromJson(asJson(j)));

  Future<void> livekitMute(String roomId, {String? userId}) =>
      _api.post('/rooms/$roomId/livekit/mute', data: {'userId': ?userId}, parse: (_) {});

  Future<void> livekitKick(String roomId, String userId) =>
      _api.post('/rooms/$roomId/livekit/kick', data: {'userId': userId}, parse: (_) {});
}

@Riverpod(keepAlive: true)
RoomsRepository roomsRepository(Ref ref) => RoomsRepository(
  ref.watch(apiClientProvider),
  onCreated: (roomId) => ref.read(createdRoomsProvider.notifier).add(roomId),
);

@riverpod
Future<List<RoomSummary>> myRooms(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(roomsRepositoryProvider).mine();
}

/// The home list's first page; a join decision or a request read it again.
@riverpod
Future<Paged<LobbyRoom>> lobbyRooms(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(roomsRepositoryProvider).lobby(lang: ref.watch(localeControllerProvider).wire);
}

@riverpod
Future<Paged<RoomSummary>> publicRooms(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(roomsRepositoryProvider).public(lang: ref.watch(localeControllerProvider).wire);
}
