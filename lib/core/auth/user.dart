import 'package:freezed_annotation/freezed_annotation.dart';

part 'user.freezed.dart';
part 'user.g.dart';

@freezed
abstract class User with _$User {
  const factory User({
    required String id,
    required String name,
    String? email,

    /// E.164, set only for an account made with a phone number (its `email` is null).
    String? phone,
    String? username,
    String? avatarUrl,
    String? bio,
    @Default('ar-EG') String locale,
    String? country,
    String? timezone,
    @Default(false) bool isAdmin,

    /// Has the moderator tools (handoff 12.1); only an Architecto admin sets it.
    @Default(false) bool isSuperAdmin,
    @Default(false) bool isGuest,
    @Default(false) bool isEmailVerified,
    @Default(0) int trustLevel,
    @Default(0) int xp,
    @Default(0) int coins,
    @Default(true) bool pushEnabled,
    @Default(true) bool leaguesEnabled,
    DateTime? createdAt,
    SubscriptionInfo? subscription,
  }) = _User;

  const User._();

  factory User.fromJson(Map<String, dynamic> json) => _$UserFromJson(json);

  String get displayName => name.trim().isEmpty ? (username ?? '') : name;
}

@freezed
abstract class SubscriptionInfo with _$SubscriptionInfo {
  const factory SubscriptionInfo({
    String? planSlug,
    String? status,
    DateTime? currentPeriodEnd,
    String? provider,
  }) = _SubscriptionInfo;

  const SubscriptionInfo._();

  factory SubscriptionInfo.fromJson(Map<String, dynamic> json) => _$SubscriptionInfoFromJson(json);

  /// Paid access holds while ACTIVE, or CANCELLED / PAST_DUE with time left.
  bool get isActive {
    if (status == 'ACTIVE') return true;
    if ((status == 'CANCELLED' || status == 'PAST_DUE') && currentPeriodEnd != null) {
      return currentPeriodEnd!.isAfter(DateTime.now().toUtc());
    }
    return false;
  }
}

@freezed
abstract class Session with _$Session {
  const factory Session({
    required User user,
    required String accessToken,
    required String refreshToken,
  }) = _Session;

  factory Session.fromJson(Map<String, dynamic> json) => _$SessionFromJson(json);
}
