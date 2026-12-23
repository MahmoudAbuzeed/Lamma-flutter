import 'package:freezed_annotation/freezed_annotation.dart';

part 'moderation_models.freezed.dart';
part 'moderation_models.g.dart';

/// A warning the player has not acknowledged yet (`GET /me/warnings`, `moderation:warning`).
@freezed
abstract class MyWarning with _$MyWarning {
  const factory MyWarning({required String id, @Default('') String reason, DateTime? createdAt}) =
      _MyWarning;

  factory MyWarning.fromJson(Map<String, dynamic> json) => _$MyWarningFromJson(json);
}

/// Someone named on a moderation row: the player, or the moderator who acted.
@freezed
abstract class ModPerson with _$ModPerson {
  const factory ModPerson({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
  }) = _ModPerson;

  factory ModPerson.fromJson(Map<String, dynamic> json) => _$ModPersonFromJson(json);
}

/// A row of `GET /admin/moderation/banned`.
@freezed
abstract class BannedUser with _$BannedUser {
  const factory BannedUser({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? email,
    String? banReason,
    DateTime? bannedAt,
    ModPerson? bannedBy,
    @Default(0) int warningCount,
  }) = _BannedUser;

  factory BannedUser.fromJson(Map<String, dynamic> json) => _$BannedUserFromJson(json);
}

/// A row of `GET /admin/moderation/warned`.
@freezed
abstract class WarnedUser with _$WarnedUser {
  const factory WarnedUser({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? email,
    @Default(false) bool isBanned,
    @Default(0) int warningCount,
    DateTime? lastWarnedAt,
  }) = _WarnedUser;

  factory WarnedUser.fromJson(Map<String, dynamic> json) => _$WarnedUserFromJson(json);
}

/// One warning on a player's card, newest first.
@freezed
abstract class ModWarning with _$ModWarning {
  const factory ModWarning({
    required String id,
    @Default('') String reason,
    String? roomId,
    DateTime? createdAt,
    DateTime? acknowledgedAt,
    ModPerson? issuedBy,
  }) = _ModWarning;

  factory ModWarning.fromJson(Map<String, dynamic> json) => _$ModWarningFromJson(json);
}

/// `GET /admin/moderation/users/:id`.
@freezed
abstract class ModerationCard with _$ModerationCard {
  const factory ModerationCard({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? email,
    @Default(false) bool isGuest,
    @Default(false) bool isAdmin,
    @Default(false) bool isSuperAdmin,
    @Default(false) bool isBanned,
    String? banReason,
    DateTime? bannedAt,
    ModPerson? bannedBy,
    @Default(0) int warningCount,
    @Default(<ModWarning>[]) List<ModWarning> warnings,
  }) = _ModerationCard;

  const ModerationCard._();

  factory ModerationCard.fromJson(Map<String, dynamic> json) => _$ModerationCardFromJson(json);

  /// The server refuses to act on these from the app (`MODERATION_PROTECTED`).
  bool get isProtected => isAdmin || isSuperAdmin;
}

/// A room as moderators list it (`GET /admin/moderation/rooms`), private and unlisted ones too.
@freezed
abstract class ModRoom with _$ModRoom {
  const factory ModRoom({
    required String id,
    @Default('') String code,
    String? title,
    @Default('ar-EG') String lang,
    @Default('PRIVATE') String visibility,
    @Default(true) bool listed,
    @Default('OPEN') String status,
    DateTime? lastActivityAt,
    ModPerson? host,
    @Default(0) int members,
    @Default(false) bool callActive,
    ModRoomMatch? match,

    /// Set while a player's report opens the room to a super admin; no room is watched
    /// without one (`ROOM_NOT_REPORTED`).
    ModRoomWatch? watch,
  }) = _ModRoom;

  const ModRoom._();

  factory ModRoom.fromJson(Map<String, dynamic> json) => _$ModRoomFromJson(json);

  bool get isPublic => visibility == 'PUBLIC';
}

@freezed
abstract class ModRoomWatch with _$ModRoomWatch {
  const factory ModRoomWatch({@Default(1) int reports, DateTime? until}) = _ModRoomWatch;

  factory ModRoomWatch.fromJson(Map<String, dynamic> json) => _$ModRoomWatchFromJson(json);
}

@freezed
abstract class ModRoomMatch with _$ModRoomMatch {
  const factory ModRoomMatch({
    required String id,
    String? kind,
    Map<String, dynamic>? quiz,
    Map<String, dynamic>? mode,
  }) = _ModRoomMatch;

  const ModRoomMatch._();

  factory ModRoomMatch.fromJson(Map<String, dynamic> json) => _$ModRoomMatchFromJson(json);

  /// The quiz played, or the mode's name for a game with no quiz (Aflam).
  String? get label => (quiz?['title'] as String?) ?? (mode?['name'] as String?);
}

/// The hidden seat in a room's call (`mod:watch` ack `livekit`); it may only listen and watch.
@freezed
abstract class WatchSeat with _$WatchSeat {
  const factory WatchSeat({
    required String url,
    required String token,
    String? roomName,
    String? identity,
  }) = _WatchSeat;

  factory WatchSeat.fromJson(Map<String, dynamic> json) => _$WatchSeatFromJson(json);
}
