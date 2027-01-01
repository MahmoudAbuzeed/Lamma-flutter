import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show AnswerWay, PlayDifficulty;

import '../../occasions/domain/occasion.dart';
import 'evening.dart';

part 'room_models.freezed.dart';
part 'room_models.g.dart';

/// The largest seat count a room can name; a bigger room has no limit instead.
const int maxRoomSeats = 12;

/// The room size nearest to [chosen] that a plan allowing [planMax] players
/// accepts. Null means no limit, for the size and for the plan alike.
int? roomSizeWithin(int? chosen, int? planMax) {
  final top = (planMax ?? maxRoomSeats).clamp(2, maxRoomSeats);
  if (chosen == null) return planMax == null ? null : top;
  return chosen.clamp(2, top);
}

/// `contracts/schemas/room-settings.schema.json`.
@freezed
abstract class RoomSettings with _$RoomSettings {
  const factory RoomSettings({
    /// Player seats, 2 to [maxRoomSeats]; null is a room with no limit, which
    /// the server keeps audio-only.
    int? maxPlayers,
    @Default(50) int maxSpectators,
    @Default(false) bool videoEnabled,
    @Default(true) bool allowLateJoin,
    @Default('ar-EG') String lang,
    String? hostVoice,
    @Default(false) bool autoRematch,

    /// The host's pick, shown to everyone in the lobby before the start.
    String? nextQuizId,
    String? nextModeId,

    /// `EASY | MEDIUM | HARD | RANDOM`; drawn at start when random.
    String? nextDifficulty,

    /// What the host chose for the next match; `room:start` and a rematch read
    /// them on the server. Null plays the whole quiz on the mode's own timer.
    int? nextItemCount,
    int? nextItemSeconds,

    /// `referee | table`, and whether the host answers too (party modes).
    String? nextPartyFlow,
    bool? nextHostPlays,

    /// `choices | typing`: how everyone answers the choice questions of the next match.
    String? nextAnswerWay,

    /// Aflam: the points a team needs, and the seconds an actor has on stage.
    int? nextTargetScore,
    int? nextActSeconds,

    /// A game with no quiz: `SHORT | NORMAL | LONG`.
    String? nextBoardLength,

    /// The extra set a game with no quiz is dealt from; null is the game's own.
    String? nextGameSet,

    /// A private room on the players' home list ("Show on home"); a public room always is.
    @Default(true) bool listed,

    /// Whether the players may throw things at each other (tomatoes, hearts).
    @Default(true) bool reactions,
  }) = _RoomSettings;

  const RoomSettings._();

  factory RoomSettings.fromJson(Map<String, dynamic> json) => _$RoomSettingsFromJson(json);

  bool get tableParty => nextPartyFlow == 'table';
  AnswerWay get answerWay => AnswerWay.fromWire(nextAnswerWay);
  PlayDifficulty get difficulty => PlayDifficulty.tryParse(nextDifficulty) ?? PlayDifficulty.medium;
}

/// Questions per game a host may choose; a count above the quiz is not offered.
const List<int> partyItemCounts = [5, 10, 15, 20];

/// Seconds per question a host may choose.
const List<int> partyItemSeconds = [15, 30, 45, 60];

/// A member's call state mirrored from `media:state` / `media:participant`.
@freezed
abstract class MemberMedia with _$MemberMedia {
  const factory MemberMedia({
    @Default(true) bool mic,
    @Default(false) bool cam,
    @Default(false) bool inCall,
  }) = _MemberMedia;
}

@freezed
abstract class Room with _$Room {
  const factory Room({
    required String id,

    /// Empty for someone outside a private room: the code opens it.
    @Default('') String code,
    String? title,
    @Default('ar-EG') String lang,
    @Default('PRIVATE') String visibility,
    @Default('OPEN') String status,
    String? hostUserId,
    @Default(RoomSettings()) RoomSettings settings,
    DateTime? createdAt,
    String? livekitRoom,
    String? currentMatchId,

    /// The owner of a pinned room, which stays when everyone leaves; null for any other.
    String? ownerUserId,
  }) = _Room;

  const Room._();

  factory Room.fromJson(Map<String, dynamic> json) => _$RoomFromJson(json);

  bool get isPublic => visibility == 'PUBLIC';
  bool get inMatch => status == 'IN_MATCH';
  bool get isPinned => ownerUserId != null;
}

@freezed
abstract class RoomPlayer with _$RoomPlayer {
  const factory RoomPlayer({
    required String userId,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    @Default('PLAYER') String role,
    @Default(true) bool connected,
    DateTime? joinedAt,
    int? team,

    /// What they have on, by the decor's key: around their picture, and what everyone sees
    /// when they win (contracts 0.48.0).
    String? frame,
    String? celebration,
  }) = _RoomPlayer;

  const RoomPlayer._();

  factory RoomPlayer.fromJson(Map<String, dynamic> json) => _$RoomPlayerFromJson(json);

  bool get isHost => role == 'HOST';
  bool get isSpectator => role == 'SPECTATOR';
}

/// One of the room's two sides (`RoomState.teamInfo`, `room:teams_changed`).
/// Side 0 is red and side 1 is blue; a null [name] shows the app's own.
@freezed
abstract class TeamInfo with _$TeamInfo {
  const factory TeamInfo({required int team, String? name, String? color, String? captainId}) =
      _TeamInfo;

  factory TeamInfo.fromJson(Map<String, dynamic> json) => _$TeamInfoFromJson(json);
}

/// `RoomState.scheduledRematch`: what `room:rematch_scheduled` announced.
@freezed
abstract class ScheduledRematch with _$ScheduledRematch {
  const factory ScheduledRematch({
    required String afterMatchId,
    required int startsAt,
    String? quizId,
    String? modeId,
    String? difficulty,
  }) = _ScheduledRematch;

  factory ScheduledRematch.fromJson(Map<String, dynamic> json) => _$ScheduledRematchFromJson(json);
}

/// `room:join` ack snapshot and `GET /rooms/:id`.
@freezed
abstract class RoomState with _$RoomState {
  const factory RoomState({
    required Room room,
    @Default(<RoomPlayer>[]) List<RoomPlayer> players,
    @Default(<RoomPlayer>[]) List<RoomPlayer> spectators,

    /// The auto-rematch countdown in progress when the snapshot was taken.
    ScheduledRematch? scheduledRematch,

    /// The night of four games the room is in, or null.
    Evening? evening,
    Map<String, dynamic>? me,

    /// The side each player took for a game played in two teams (0 or 1); a
    /// player with none is not in it.
    @Default(<String, int>{}) Map<String, int> teams,
    @Default(<TeamInfo>[]) List<TeamInfo> teamInfo,

    /// What the room is laid on, by the decor's key: its host's.
    String? table,

    /// Whose day it is, when the pack picked was made for one; only for who is in the room.
    Occasion? occasion,

    /// Players waiting for the host's answer, oldest first; the host's only.
    @Default(<JoinRequest>[]) List<JoinRequest> joinRequests,
  }) = _RoomState;

  const RoomState._();

  factory RoomState.fromJson(Map<String, dynamic> json) => _$RoomStateFromJson(json);

  String get myRole => me?['role'] as String? ?? 'PLAYER';
  bool get iAmHost => myRole == 'HOST';
  bool get iAmSpectator => myRole == 'SPECTATOR';

  /// Whether one more person would come in to play: a full room, and a game that takes nobody
  /// late, seat a newcomer among the watchers.
  bool get takesPlayers => takesPlayersWhile(playing: room.inMatch);

  /// The same for a phone in the room, which hears of a game before the room's status says so.
  bool takesPlayersWhile({required bool playing}) {
    if (room.status == 'CLOSED' || (playing && !room.settings.allowLateJoin)) return false;
    final seats = room.settings.maxPlayers;
    return seats == null || players.length < seats;
  }

  RoomPlayer? player(String userId) {
    for (final p in [...players, ...spectators]) {
      if (p.userId == userId) return p;
    }
    return null;
  }

  /// The players on [team], in the room's order; null is the players with no side.
  List<RoomPlayer> side(int? team) => [
    for (final p in players)
      if (teams[p.userId] == team) p,
  ];

  /// Who locks the answers of [team] in a Teams game; null for a side with nobody.
  String? captainOf(int team) {
    for (final t in teamInfo) {
      if (t.team == team && t.captainId != null) return t.captainId;
    }
    return side(team).firstOrNull?.userId;
  }

  /// Whether a game in two teams has someone on each side: a side with nobody connected
  /// takes a connected player who has none, which the server does at the start.
  bool get teamsCanStart {
    int here(int? team) => side(team).where((p) => p.connected).length;
    final empty = [0, 1].where((t) => here(t) == 0).length;
    return here(null) >= empty;
  }

  /// The name its players gave [team], if any.
  String? teamName(int team) {
    for (final t in teamInfo) {
      if (t.team == team && (t.name?.trim().isNotEmpty ?? false)) return t.name!.trim();
    }
    return null;
  }
}

/// A player asking to come into a private room (`RoomState.joinRequests`,
/// `room:join_request`).
@freezed
abstract class JoinRequest with _$JoinRequest {
  const factory JoinRequest({required String id, required RequestUser user, DateTime? createdAt}) =
      _JoinRequest;

  factory JoinRequest.fromJson(Map<String, dynamic> json) => _$JoinRequestFromJson(json);
}

@freezed
abstract class RequestUser with _$RequestUser {
  const factory RequestUser({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
  }) = _RequestUser;

  factory RequestUser.fromJson(Map<String, dynamic> json) => _$RequestUserFromJson(json);
}

/// What the viewer can do about a room on the home list (`GET /rooms/lobby`).
enum LobbyAccess {
  /// A public room: join it.
  open,

  /// Already in it.
  member,

  /// A private room: ask its host.
  request,
  pending,
  approved,

  /// The host said no a short while ago.
  rejected;

  static LobbyAccess fromWire(String? wire) => switch (wire) {
    'OPEN' => open,
    'MEMBER' => member,
    'PENDING' => pending,
    'APPROVED' => approved,
    'REJECTED' => rejected,
    _ => request,
  };

  /// Opens the room now rather than asking.
  bool get canEnter => this == open || this == member || this == approved;
}

/// A row of `GET /rooms/lobby`.
@freezed
abstract class LobbyRoom with _$LobbyRoom {
  const factory LobbyRoom({
    required String id,

    /// Null for a private room.
    String? code,
    String? title,
    @Default('ar-EG') String lang,
    @Default('PUBLIC') String visibility,
    @Default('OPEN') String status,
    @Default(RoomSettings()) RoomSettings settings,
    DateTime? lastActivityAt,
    RequestUser? host,
    @Default(0) int members,
    @JsonKey(fromJson: LobbyAccess.fromWire, toJson: _accessToWire)
    @Default(LobbyAccess.request)
    LobbyAccess access,
  }) = _LobbyRoom;

  const LobbyRoom._();

  factory LobbyRoom.fromJson(Map<String, dynamic> json) => _$LobbyRoomFromJson(json);

  bool get isPublic => visibility == 'PUBLIC';
  bool get inMatch => status == 'IN_MATCH';
}

String _accessToWire(LobbyAccess a) => a.name.toUpperCase();

/// Rows of `GET /rooms/mine` and `GET /rooms/public`.
@freezed
abstract class RoomSummary with _$RoomSummary {
  const factory RoomSummary({
    required String id,
    required String code,
    String? title,
    @Default('ar-EG') String lang,
    @Default('OPEN') String status,
    @Default('PRIVATE') String visibility,
    String? hostUserId,
    DateTime? lastActivityAt,
    @Default(0) int members,
    String? myRole,
    Map<String, dynamic>? host,

    /// The owner of a pinned room. Such a room is on the list of everyone who plays in it,
    /// with a seat in it now ([seated]) or not.
    String? ownerUserId,
    @Default(true) bool seated,

    /// How many of its players are in it right now.
    @Default(0) int connected,
  }) = _RoomSummary;

  const RoomSummary._();

  factory RoomSummary.fromJson(Map<String, dynamic> json) => _$RoomSummaryFromJson(json);

  bool get isPinned => ownerUserId != null;
}

/// `POST /rooms/:id/call`: how many players were told, out of those who are not in the room.
@freezed
abstract class RoomCall with _$RoomCall {
  const factory RoomCall({
    @Default(0) int notified,
    @Default(0) int away,

    /// When the room can be called again (epoch ms); null is now.
    int? nextCallAt,
  }) = _RoomCall;

  factory RoomCall.fromJson(Map<String, dynamic> json) => _$RoomCallFromJson(json);
}

/// `POST /rooms/:id/invites`.
@freezed
abstract class RoomInvite with _$RoomInvite {
  const factory RoomInvite({
    required String code,
    required String link,
    String? whatsapp,
    DateTime? expiresAt,
    String? delivery,
  }) = _RoomInvite;

  const RoomInvite._();

  factory RoomInvite.fromJson(Map<String, dynamic> json) => _$RoomInviteFromJson(json);

  /// The words the server puts in the WhatsApp link (the room's name and the link), or the
  /// link alone.
  String get message => Uri.tryParse(whatsapp ?? '')?.queryParameters['text'] ?? link;
}

/// `GET /invites/:code`.
@freezed
abstract class InviteInfo with _$InviteInfo {
  const factory InviteInfo({
    @Default('ROOM') String kind,
    Map<String, dynamic>? room,
    Map<String, dynamic>? fromUser,
  }) = _InviteInfo;

  const InviteInfo._();

  factory InviteInfo.fromJson(Map<String, dynamic> json) => _$InviteInfoFromJson(json);

  String? get roomId => room?['id'] as String?;
  String? get roomCode => room?['code'] as String?;
  String? get roomTitle => room?['title'] as String?;
  String? get hostName => (room?['host'] as Map<String, dynamic>?)?['name'] as String?;
}

/// `POST /rooms/:id/livekit/token`.
@freezed
abstract class LiveKitGrant with _$LiveKitGrant {
  const factory LiveKitGrant({
    required String url,
    required String token,
    String? roomName,
    @Default(true) bool canPublish,
    @Default(false) bool videoAllowed,
    Map<String, dynamic>? policy,
  }) = _LiveKitGrant;

  const LiveKitGrant._();

  factory LiveKitGrant.fromJson(Map<String, dynamic> json) => _$LiveKitGrantFromJson(json);

  int get maxVideoHeight => (policy?['maxVideoHeight'] as num?)?.toInt() ?? 360;

  /// What an Aflam actor may capture at while on stage, whatever the plan.
  int get stageVideoHeight => (policy?['stageVideoHeight'] as num?)?.toInt() ?? maxVideoHeight;
  bool get simulcast => policy?['simulcast'] != false;
  bool get adaptiveStream => policy?['adaptiveStream'] != false;
  bool get dynacast => policy?['dynacast'] != false;
}
