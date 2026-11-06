import 'package:freezed_annotation/freezed_annotation.dart';

part 'social_models.freezed.dart';
part 'social_models.g.dart';

@freezed
abstract class Presence with _$Presence {
  const factory Presence({@Default('offline') String status, @Default(0) int at}) = _Presence;

  factory Presence.fromJson(Map<String, dynamic> json) => _$PresenceFromJson(json);
}

@freezed
abstract class Friend with _$Friend {
  const factory Friend({
    required String id,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? country,
    @Default(0) int xp,
    Presence? presence,
  }) = _Friend;

  const Friend._();

  factory Friend.fromJson(Map<String, dynamic> json) => _$FriendFromJson(json);

  String get status => presence?.status ?? 'offline';
  bool get online => status != 'offline';
}

/// A pending request; the other party sits in `user` (or `from` / `to`).
@freezed
abstract class FriendRequest with _$FriendRequest {
  const factory FriendRequest({
    required String id,
    Map<String, dynamic>? user,
    Map<String, dynamic>? from,
    Map<String, dynamic>? to,
    DateTime? createdAt,
  }) = _FriendRequest;

  const FriendRequest._();

  factory FriendRequest.fromJson(Map<String, dynamic> json) => _$FriendRequestFromJson(json);

  Map<String, dynamic> get other => user ?? from ?? to ?? const {};
  String get otherName => other['name'] as String? ?? other['username'] as String? ?? '';
  String? get otherId => other['id'] as String?;
}

@freezed
abstract class FriendRequests with _$FriendRequests {
  const factory FriendRequests({
    @Default(<FriendRequest>[]) List<FriendRequest> incoming,
    @Default(<FriendRequest>[]) List<FriendRequest> outgoing,
  }) = _FriendRequests;

  factory FriendRequests.fromJson(Map<String, dynamic> json) => _$FriendRequestsFromJson(json);
}
