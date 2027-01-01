import 'dart:async';

import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/socket/ack.dart';
import '../../../core/socket/game_event.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../aflam/domain/aflam_models.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/match_models.dart';
import '../../occasions/domain/occasion.dart';
import '../domain/evening.dart';
import '../domain/room_models.dart';
import '../domain/room_reaction.dart';
import 'pending_invites.dart';
import 'rooms_repository.dart';

part 'room_controller.freezed.dart';
part 'room_controller.g.dart';

enum RoomStatus { idle, joining, joined, left, kicked, closed, error }

@freezed
abstract class RoomSession with _$RoomSession {
  const factory RoomSession({
    @Default(RoomStatus.idle) RoomStatus status,
    RoomState? state,
    RoomInvite? invite,
    String? matchId,
    DateTime? rematchAt,
    String? rematchQuizId,
    String? rematchModeId,
    Object? error,
    String? lastErrorCode,
    @Default(<String, MemberMedia>{}) Map<String, MemberMedia> media,

    /// Bumped when the host mutes me or everyone; [mutedUserId] null = everyone.
    @Default(0) int mutedSeq,
    String? mutedUserId,

    /// When the players of a pinned room can be called again; null is now.
    DateTime? callAgainAt,
  }) = _RoomSession;

  const RoomSession._();

  bool get iAmHost => state?.iAmHost ?? false;
  bool get inMatch => matchId != null;
  Evening? get evening => state?.evening;
}

/// One social room: joins over the socket, mirrors `room:*` events, and
/// exposes the host actions. Keyed by room id.
@riverpod
class RoomController extends _$RoomController {
  StreamSubscription<GameEvent>? _sub;
  DateTime? _lastChime;

  /// Two people joining together ring once.
  static const chimeGap = Duration(seconds: 2);

  @override
  RoomSession build(String roomId) {
    final socket = ref.watch(gameSocketProvider);
    _sub = socket?.events.listen(_onEvent);
    ref.onDispose(() {
      _sub?.cancel();
      if (socket?.currentRoomId == roomId) {
        socket?.currentRoomId = null;
        socket?.onRejoined = null;
        socket?.onRejoinRefused = null;
      }
    });
    return const RoomSession();
  }

  String get _myUserId => ref.read(authControllerProvider).user?.id ?? '';

  Future<bool> join({String? code, String? inviteCode}) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) {
      state = state.copyWith(status: RoomStatus.error, lastErrorCode: 'NOT_CONNECTED');
      return false;
    }
    state = state.copyWith(status: RoomStatus.joining, error: null, lastErrorCode: null);
    final ack = await socket.emitAck('room:join', {
      if (code != null) 'code': code else 'roomId': roomId,
      'inviteCode': ?inviteCode,
    });
    switch (ack) {
      case AckOk(:final data):
        _applyJoin(data);
        socket
          ..currentRoomId = roomId
          ..onRejoined = _applyJoin
          ..onRejoinRefused = _rejoinRefused;
        ref
            .read(pendingInvitesProvider.notifier)
            .joined(roomId: roomId, roomCode: state.state?.room.code ?? code);
        return true;
      case AckErr(:final code):
        state = state.copyWith(status: RoomStatus.error, lastErrorCode: code, error: ack);
        return false;
    }
  }

  void _applyJoin(Map<String, dynamic> data) {
    final snapshot = data['snapshot'];
    final match = data['match'];
    final roomState = snapshot is Map<String, dynamic> ? RoomState.fromJson(snapshot) : state.state;
    String? matchId = state.matchId;
    if (match is Map<String, dynamic>) {
      final snap = MatchSnapshot.fromWire(match);
      matchId = snap.matchId ?? roomState?.room.currentMatchId ?? matchId;
      if (matchId != null) ref.read(matchControllerProvider(matchId).notifier).applySnapshot(snap);
    } else {
      matchId = roomState?.room.currentMatchId;
    }
    state = state.copyWith(status: RoomStatus.joined, state: roomState, matchId: matchId);
    if (snapshot is Map<String, dynamic>) {
      final rematch = roomState?.scheduledRematch;
      state = state.copyWith(
        rematchAt: rematch == null ? null : DateTime.fromMillisecondsSinceEpoch(rematch.startsAt),
        rematchQuizId: rematch?.quizId ?? state.rematchQuizId,
        rematchModeId: rematch?.modeId ?? state.rematchModeId,
      );
    }
  }

  void _onEvent(GameEvent e) {
    final s = state.state;
    if (e is MatchEvent && e.name == 'match:pending' && e.roomId == roomId) {
      state = state.copyWith(matchId: e.matchId, rematchAt: null);
      return;
    }
    if (e is MediaEvent) {
      _onMedia(e);
      return;
    }
    if (e is! RoomEvent) return;
    final data = e.data;
    if (data['roomId'] != null && data['roomId'] != roomId) return;
    switch (e.name) {
      case 'room:player_joined':
        if (s == null) return;
        final p = RoomPlayer.fromJson(data['player'] as Map<String, dynamic>);
        final others = s.players.where((x) => x.userId != p.userId).toList();
        final spectators = s.spectators.where((x) => x.userId != p.userId).toList();
        state = state.copyWith(
          state: p.isSpectator
              ? s.copyWith(spectators: [...spectators, p], players: others)
              : s.copyWith(players: [...others, p], spectators: spectators),
        );
      case 'room:player_left':
        if (s == null) return;
        final id = data['userId'] as String?;
        state = state.copyWith(
          state: s.copyWith(
            players: s.players.where((p) => p.userId != id).toList(),
            spectators: s.spectators.where((p) => p.userId != id).toList(),
          ),
        );
      case 'room:presence':
        if (s == null) return;
        final id = data['userId'] as String?;
        final connected = data['connected'] == true;
        state = state.copyWith(
          state: s.copyWith(
            players: [
              for (final p in s.players) p.userId == id ? p.copyWith(connected: connected) : p,
            ],
            spectators: [
              for (final p in s.spectators) p.userId == id ? p.copyWith(connected: connected) : p,
            ],
          ),
        );
      case 'room:host_changed':
        if (s == null) return;
        final hostId = data['hostUserId'] as String?;
        state = state.copyWith(
          state: s.copyWith(
            room: s.room.copyWith(hostUserId: hostId),
            players: [
              for (final p in s.players)
                p.copyWith(role: p.userId == hostId ? 'HOST' : (p.isHost ? 'PLAYER' : p.role)),
            ],
            me: {'role': hostId == _myUserId ? 'HOST' : (s.myRole == 'HOST' ? 'PLAYER' : s.myRole)},
            joinRequests: hostId == _myUserId ? s.joinRequests : const [],
          ),
        );
        // A host who takes over reads the waiting list the last one had.
        if (hostId == _myUserId) unawaited(refreshJoinRequests());
      case 'room:join_request':
        if (s == null) return;
        final raw = data['request'];
        if (raw is! Map<String, dynamic>) return;
        final req = JoinRequest.fromJson(raw);
        state = state.copyWith(
          state: s.copyWith(
            joinRequests: [
              for (final r in s.joinRequests)
                if (r.id != req.id) r,
              req,
            ],
          ),
        );
      case 'room:join_request_cancelled':
        if (s == null) return;
        _dropRequest(data['requestId'] as String?);
      case 'room:settings_changed':
        _applySettings(data['settings']);
        _applyOccasion(data);
      case 'room:info_changed':
        _applyInfo(title: data['title'] as String?, ownerUserId: data['ownerUserId'] as String?);
      case 'room:role_changed':
        if (s == null) return;
        final id = data['userId'] as String?;
        final role = data['role'] as String? ?? 'PLAYER';
        final all = [...s.players, ...s.spectators];
        final changed = [for (final p in all) p.userId == id ? p.copyWith(role: role) : p];
        state = state.copyWith(
          state: s.copyWith(
            players: changed.where((p) => !p.isSpectator).toList(),
            spectators: changed.where((p) => p.isSpectator).toList(),
            me: id == _myUserId ? {'role': role} : s.me,
          ),
        );
      case 'room:kicked':
        state = state.copyWith(status: RoomStatus.kicked);
      case 'room:closed':
        state = state.copyWith(status: RoomStatus.closed);
      case 'room:rematch_scheduled':
        final at = (data['startsAt'] as num?)?.toInt();
        state = state.copyWith(
          rematchAt: at == null ? null : DateTime.fromMillisecondsSinceEpoch(at),
          rematchQuizId: data['quizId'] as String?,
          rematchModeId: data['modeId'] as String?,
          matchId: null,
        );
      case 'room:evening':
        if (s == null) return;
        final evening = data['evening'];
        state = state.copyWith(
          state: s.copyWith(
            evening: evening is Map ? Evening.fromJson(Map<String, dynamic>.from(evening)) : null,
          ),
        );
      case 'room:rematch_cancelled':
        state = state.copyWith(rematchAt: null);
      case 'room:teams_changed':
        _applyTeams(data);
    }
  }

  void _dropRequest(String? requestId) {
    final s = state.state;
    if (s == null || requestId == null) return;
    state = state.copyWith(
      state: s.copyWith(
        joinRequests: [
          for (final r in s.joinRequests)
            if (r.id != requestId) r,
        ],
      ),
    );
  }

  /// Reads the waiting list again (a host who just took over, a sheet opened).
  Future<void> refreshJoinRequests() async {
    if (!(state.state?.iAmHost ?? false)) return;
    try {
      final list = await ref.read(roomsRepositoryProvider).joinRequests(roomId);
      final s = state.state;
      if (s != null && ref.mounted) state = state.copyWith(state: s.copyWith(joinRequests: list));
    } on ApiException {
      // The list stays as the events left it.
    }
  }

  /// The host lets a player in or turns them away. A request already answered or taken
  /// back is simply gone; any other refusal is rethrown for the sheet to show.
  Future<void> decideJoinRequest(String requestId, {required bool approve}) async {
    try {
      await ref
          .read(roomsRepositoryProvider)
          .decideJoinRequest(roomId, requestId, approve: approve);
    } on ApiHttpError catch (e) {
      if (e.code != 'JOIN_REQUEST_NOT_FOUND') rethrow;
    }
    if (ref.mounted) _dropRequest(requestId);
  }

  /// The whole roster of the two sides, as the event and the team acks carry it.
  void _applyTeams(Map<String, dynamic> data) {
    final s = state.state;
    final teams = data['teams'];
    if (s == null || teams is! Map) return;
    final info = data['teamInfo'];
    state = state.copyWith(
      state: s.copyWith(
        teams: {
          for (final e in teams.entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt(),
        },
        teamInfo: info is List
            ? [
                for (final t in info)
                  if (t is Map) TeamInfo.fromJson(Map<String, dynamic>.from(t)),
              ]
            : s.teamInfo,
      ),
    );
  }

  void _onMedia(MediaEvent e) {
    final s = state.state;
    if (s == null || ref.read(gameSocketProvider)?.currentRoomId != roomId) return;
    final d = e.data;
    final userId = d['userId'] as String?;
    switch (e.name) {
      case 'media:state' when userId != null:
        final before = state.media[userId];
        final m = before ?? const MemberMedia(inCall: true);
        final mic = d['mic'] == true;
        final cam = d['cam'] == true;
        state = state.copyWith(
          media: {
            ...state.media,
            userId: m.copyWith(mic: mic, cam: cam),
          },
        );
        // A first word from someone off the call means they came on it; a camera
        // turning on is news too. A mirror with everything off is someone leaving.
        final cameOn = (before == null || !before.inCall) && (mic || cam);
        if (cameOn || (cam && !(before?.cam ?? false))) _chime(userId);
      case 'media:participant' when userId != null:
        final joined = d['joined'] == true;
        if (joined && !(state.media[userId]?.inCall ?? false)) _chime(userId);
        state = state.copyWith(
          media: {
            ...state.media,
            userId: joined
                ? (state.media[userId] ?? const MemberMedia()).copyWith(inCall: true)
                : const MemberMedia(mic: false),
          },
        );
      case 'media:muted' when d['byHost'] == true:
        if (userId != null && userId != _myUserId) {
          final m = state.media[userId];
          if (m != null) {
            state = state.copyWith(media: {...state.media, userId: m.copyWith(mic: false)});
          }
          return;
        }
        state = state.copyWith(mutedSeq: state.mutedSeq + 1, mutedUserId: userId);
    }
  }

  /// Tells the room someone else came on the voice or video call.
  void _chime(String userId) {
    if (userId == _myUserId) return;
    final now = DateTime.now();
    final last = _lastChime;
    if (last != null && now.difference(last) < chimeGap) return;
    _lastChime = now;
    unawaited(ref.read(sfxServiceProvider).play(Sfx.callJoin));
  }

  Future<AckErr<Map<String, dynamic>>?> _hostEmit(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck(event, {'roomId': roomId, ...payload});
    return ack.errorOrNull;
  }

  /// The ack carries the settings as saved: they are applied at once, so a
  /// start right after a patch plays what was just picked even when the
  /// broadcast comes later.
  Future<AckErr<Map<String, dynamic>>?> updateSettings(Map<String, dynamic> patch) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('room:settings', {'roomId': roomId, 'patch': patch});
    if (ack is AckOk<Map<String, dynamic>>) _applySettings(ack.data['settings']);
    return ack.errorOrNull;
  }

  /// Throws something at [toUserId], or at the whole room. It is shown when the server sends it
  /// back to everyone; one that is refused (too many at once, the host turned it off) is just
  /// not shown.
  Future<void> react(ReactionKind kind, {String? toUserId}) async {
    await ref.read(gameSocketProvider)?.emitAck('room:react', {
      'roomId': roomId,
      'kind': kind.name,
      'toUserId': ?toUserId,
    });
  }

  void _applySettings(Object? settings) {
    final s = state.state;
    if (s == null || settings is! Map) return;
    final next = RoomSettings.fromJson(Map<String, dynamic>.from(settings));
    state = state.copyWith(
      state: s.copyWith(room: s.room.copyWith(settings: next)),
    );
  }

  /// The pack picked may be one made for somebody's day. An older server says nothing.
  void _applyOccasion(Map<String, dynamic> data) {
    final s = state.state;
    if (s == null || !data.containsKey('occasion')) return;
    final o = data['occasion'];
    state = state.copyWith(
      state: s.copyWith(
        occasion: o is Map ? Occasion.fromJson(Map<String, dynamic>.from(o)) : null,
      ),
    );
  }

  Future<AckErr<Map<String, dynamic>>?> kick(String userId) =>
      _hostEmit('room:kick', {'userId': userId});

  Future<AckErr<Map<String, dynamic>>?> promote(String userId, String role) =>
      _hostEmit('room:promote', {'userId': userId, 'role': role});

  /// Starts a match; the `match:pending` event carries the id to everyone.
  Future<AckErr<Map<String, dynamic>>?> start({
    required String quizId,
    required String modeRef,
    String? kind,
    String? difficulty,
  }) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('room:start', {
      'roomId': roomId,
      'quizId': quizId,
      'modeId': modeRef,
      'kind': ?kind,
      'difficulty': ?difficulty,
    });
    if (ack is AckOk<Map<String, dynamic>>) {
      state = state.copyWith(matchId: ack.data['matchId'] as String?, rematchAt: null);
      return null;
    }
    return ack.errorOrNull;
  }

  /// Takes a side for the next game played in two teams, or leaves it with a
  /// null [team]. [userId] moves another player and is the host's only.
  Future<AckErr<Map<String, dynamic>>?> setTeam(int? team, {String? userId}) =>
      _teamEmit('room:team', {'team': team, 'userId': ?userId});

  /// Host: deals every player a side at random.
  Future<AckErr<Map<String, dynamic>>?> shuffleTeams() =>
      _teamEmit('room:teams', {'action': 'shuffle'});

  /// Names a side or hands its armband to [captainId]: that side's captain, or the host.
  Future<AckErr<Map<String, dynamic>>?> editTeam(int team, {String? name, String? captainId}) =>
      _teamEmit('room:team_edit', {'team': team, 'name': ?name, 'captainId': ?captainId});

  Future<AckErr<Map<String, dynamic>>?> _teamEmit(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck(event, {'roomId': roomId, ...payload});
    if (ack is AckOk<Map<String, dynamic>>) _applyTeams(ack.data);
    return ack.errorOrNull;
  }

  /// Starts an Aflam game: no quiz, two sides, video. The server reads what
  /// is not given here from the room's settings, then from the mode.
  Future<AckErr<Map<String, dynamic>>?> startAflam({
    int? targetScore,
    int? actSeconds,
    String? difficulty,
  }) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('room:start', {
      'roomId': roomId,
      'modeId': aflamModeRef,
      'targetScore': ?targetScore,
      'actSeconds': ?actSeconds,
      'difficulty': ?difficulty,
    });
    if (ack is AckOk<Map<String, dynamic>>) {
      state = state.copyWith(matchId: ack.data['matchId'] as String?, rematchAt: null);
      return null;
    }
    return ack.errorOrNull;
  }

  /// Host: starts a game with no quiz. Its length comes from the room's settings.
  Future<AckErr<Map<String, dynamic>>?> startBoard(String modeRef) async {
    final socket = ref.read(gameSocketProvider);
    if (socket == null) return const AckErr(code: 'NOT_CONNECTED', message: '');
    final ack = await socket.emitAck('room:start', {'roomId': roomId, 'modeId': modeRef});
    if (ack is AckOk<Map<String, dynamic>>) {
      state = state.copyWith(matchId: ack.data['matchId'] as String?, rematchAt: null);
      return null;
    }
    return ack.errorOrNull;
  }

  /// Host, between two games of a night: the next one now.
  Future<AckErr<Map<String, dynamic>>?> nextOfEvening() => _evening('next');

  /// Host: the night ends with the table as it stands.
  Future<AckErr<Map<String, dynamic>>?> stopEvening() => _evening('stop');

  Future<AckErr<Map<String, dynamic>>?> _evening(String action) =>
      _hostEmit('room:evening', {'action': action});

  Future<RoomInvite?> createInvite({String? toUserId}) async {
    try {
      final invite = await ref.read(roomsRepositoryProvider).invite(roomId, toUserId: toUserId);
      if (toUserId == null) state = state.copyWith(invite: invite);
      return invite;
    } on ApiException catch (e) {
      state = state.copyWith(error: e);
      return null;
    }
  }

  /// The server closes a room nobody has been connected to for half an hour,
  /// and nobody is connected to hear `room:closed` then: the rejoin after the
  /// app comes back is where it learns the room is gone.
  void _rejoinRefused(String code) {
    if (code != 'ROOM_NOT_FOUND') return;
    final socket = ref.read(gameSocketProvider);
    if (socket?.currentRoomId == roomId) {
      socket
        ?..currentRoomId = null
        ..onRejoined = null
        ..onRejoinRefused = null;
    }
    state = state.copyWith(status: RoomStatus.closed);
  }

  /// The lobby closes without waiting for this, so it may finish after the
  /// controller is gone.
  Future<void> leave() async {
    final socket = ref.read(gameSocketProvider);
    if (socket != null) {
      // Cleared first, so a reconnect while the ack is on its way doesn't rejoin.
      if (socket.currentRoomId == roomId) {
        socket
          ..currentRoomId = null
          ..onRejoined = null
          ..onRejoinRefused = null;
      }
      await socket.emitAck('room:leave', {'roomId': roomId});
    }
    if (ref.mounted) state = state.copyWith(status: RoomStatus.left);
  }

  void _applyInfo({required String? title, required String? ownerUserId}) {
    final s = state.state;
    if (s == null) return;
    state = state.copyWith(
      state: s.copyWith(
        room: s.room.copyWith(title: title, ownerUserId: ownerUserId),
      ),
    );
  }

  /// Pins the room to me, its host. The refusals of these five are thrown for the screen to show.
  Future<void> pin(String title) async {
    final room = (await ref.read(roomsRepositoryProvider).pin(roomId, title: title)).room;
    if (!ref.mounted) return;
    _applyInfo(title: room.title, ownerUserId: room.ownerUserId);
    ref.invalidate(myRoomsProvider);
  }

  /// Lets my pinned room go; it closes once nobody is in it.
  Future<void> unpin() async {
    await ref.read(roomsRepositoryProvider).unpin(roomId);
    if (!ref.mounted) return;
    _applyInfo(title: state.state?.room.title, ownerUserId: null);
    ref.invalidate(myRoomsProvider);
  }

  /// Takes someone else's pinned room off my home; I stay in it for now.
  Future<void> forget() async {
    await ref.read(roomsRepositoryProvider).forget(roomId);
    if (ref.mounted) ref.invalidate(myRoomsProvider);
  }

  Future<void> rename(String title) async {
    final saved = await ref.read(roomsRepositoryProvider).rename(roomId, title);
    if (!ref.mounted) return;
    _applyInfo(title: saved, ownerUserId: state.state?.room.ownerUserId);
    ref.invalidate(myRoomsProvider);
  }

  /// Calls the players who are not here. A call somebody else made a moment ago starts the
  /// same wait.
  Future<RoomCall> callPlayers() async {
    try {
      final call = await ref.read(roomsRepositoryProvider).call(roomId);
      final next = call.nextCallAt;
      if (ref.mounted) {
        state = state.copyWith(
          callAgainAt: next == null ? null : DateTime.fromMillisecondsSinceEpoch(next),
        );
      }
      return call;
    } on ApiHttpError catch (e) {
      final seconds = (e.params?['seconds'] as num?)?.toInt();
      if (e.code == ErrorCodes.roomCallCooldown && seconds != null && ref.mounted) {
        state = state.copyWith(callAgainAt: DateTime.now().add(Duration(seconds: seconds)));
      }
      rethrow;
    }
  }

  Future<void> close() async {
    try {
      await ref.read(roomsRepositoryProvider).close(roomId);
    } on ApiException catch (e) {
      state = state.copyWith(error: e);
    }
  }

  void sendMediaState({required bool mic, required bool cam}) =>
      ref.read(gameSocketProvider)?.emit('media:state', {'roomId': roomId, 'mic': mic, 'cam': cam});
}
