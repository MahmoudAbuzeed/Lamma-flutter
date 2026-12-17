import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/paged.dart';
import '../../../core/providers/core_providers.dart';
import '../../match/domain/match_models.dart';
import '../../rooms/domain/room_models.dart';
import '../domain/moderation_models.dart';

part 'moderation_repository.g.dart';

/// The player's own warnings, and the moderator tools a super admin has (handoff 3.3, 12.1).
class ModerationRepository {
  ModerationRepository(this._api);

  final ApiClient _api;

  /// Warnings not acknowledged yet, oldest first.
  Future<List<MyWarning>> myWarnings() => _api.get(
    '/me/warnings',
    parse: (j) => (asJson(j)['items'] as List<dynamic>? ?? const [])
        .map((e) => MyWarning.fromJson(e as Map<String, dynamic>))
        .toList(),
  );

  Future<void> acknowledge(String warningId) =>
      _api.post('/me/warnings/$warningId/ack', parse: (_) {});

  Future<Paged<ModRoom>> rooms({String? search, String? cursor}) => _api.get(
    '/admin/moderation/rooms',
    query: {'search': _blankToNull(search), 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), ModRoom.fromJson),
  );

  Future<Paged<BannedUser>> banned({String? search, String? cursor}) => _api.get(
    '/admin/moderation/banned',
    query: {'search': _blankToNull(search), 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), BannedUser.fromJson),
  );

  Future<Paged<WarnedUser>> warned({String? search, String? cursor}) => _api.get(
    '/admin/moderation/warned',
    query: {'search': _blankToNull(search), 'cursor': cursor},
    parse: (j) => Paged.fromJson(asJson(j), WarnedUser.fromJson),
  );

  /// The room as an unseen watcher sees it, read again while watching.
  Future<({RoomState room, MatchSnapshot? match})> roomView(String roomId) => _api.get(
    '/admin/moderation/rooms/$roomId',
    parse: (j) {
      final m = asJson(j);
      final match = m['match'];
      return (
        room: RoomState.fromJson(asJson(m['room'])),
        match: match is Map<String, dynamic> ? MatchSnapshot.fromWire(match) : null,
      );
    },
  );

  Future<ModerationCard> card(String userId) =>
      _api.get('/admin/moderation/users/$userId', parse: (j) => ModerationCard.fromJson(asJson(j)));

  /// Returns how many warnings the player has now.
  Future<int> warn(String userId, String reason, {String? roomId}) => _api.post(
    '/admin/moderation/users/$userId/warnings',
    data: {'reason': reason, 'roomId': ?roomId},
    parse: (j) => (asJson(j)['warningCount'] as num?)?.toInt() ?? 0,
  );

  Future<void> ban(String userId, String reason, {String? roomId}) => _api.post(
    '/admin/moderation/users/$userId/ban',
    data: {'reason': reason, 'roomId': ?roomId},
    parse: (_) {},
  );

  Future<void> unban(String userId) =>
      _api.post('/admin/moderation/users/$userId/unban', parse: (_) {});

  static String? _blankToNull(String? s) => (s == null || s.trim().isEmpty) ? null : s.trim();
}

@Riverpod(keepAlive: true)
ModerationRepository moderationRepository(Ref ref) =>
    ModerationRepository(ref.watch(apiClientProvider));

/// Whether the signed-in player has the moderator tools.
@riverpod
bool isModerator(Ref ref) =>
    ref.watch(authControllerProvider.select((s) => s.user?.isSuperAdmin ?? false));

@riverpod
Future<ModerationCard> moderationCard(Ref ref, String userId) =>
    ref.watch(moderationRepositoryProvider).card(userId);
