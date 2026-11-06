import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/utils/cache_for.dart';
import '../../match/domain/match_models.dart';
import '../domain/room_models.dart';

part 'rooms_repository.g.dart';

class RoomsRepository {
  RoomsRepository(this._api);

  final ApiClient _api;

  Future<RoomState> create({
    String? title,
    String? lang,
    String? visibility,
    Map<String, dynamic>? settings,
  }) => _api.post(
    '/rooms',
    data: {
      if (title != null && title.isNotEmpty) 'title': title,
      'lang': ?lang,
      'visibility': ?visibility,
      'settings': ?settings,
    },
    parse: (j) => RoomState.fromJson(asJson(j)),
  );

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
RoomsRepository roomsRepository(Ref ref) => RoomsRepository(ref.watch(apiClientProvider));

@riverpod
Future<List<RoomSummary>> myRooms(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(roomsRepositoryProvider).mine();
}

@riverpod
Future<Paged<RoomSummary>> publicRooms(Ref ref) {
  ref.cacheFor(const Duration(seconds: 20));
  return ref.watch(roomsRepositoryProvider).public(lang: ref.watch(localeControllerProvider).wire);
}
