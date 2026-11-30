import 'package:freezed_annotation/freezed_annotation.dart';

import '../../quiz/domain/quiz_card.dart';

part 'progress.freezed.dart';
part 'progress.g.dart';

@freezed
abstract class Streak with _$Streak {
  const factory Streak({
    @Default(0) int currentStreak,
    @Default(0) int longestStreak,
    @Default(false) bool playedToday,
    @Default(0) int freezesAvailable,
    @Default(false) bool atRisk,
  }) = _Streak;

  factory Streak.fromJson(Map<String, dynamic> json) => _$StreakFromJson(json);
}

@freezed
abstract class LeagueMember with _$LeagueMember {
  const factory LeagueMember({
    required int rank,
    required String userId,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    String? country,
    @Default(0) int weeklyXp,
    @Default(false) bool isMe,
  }) = _LeagueMember;

  factory LeagueMember.fromJson(Map<String, dynamic> json) => _$LeagueMemberFromJson(json);
}

@freezed
abstract class League with _$League {
  const factory League({
    @Default('BRONZE') String tier,
    DateTime? weekStart,
    @Default(0) int size,
    @Default(7) int promoteCutoff,
    @Default(0) int demoteCutoff,
    int? myRank,
    @Default(<LeagueMember>[]) List<LeagueMember> members,
  }) = _League;

  const League._();

  factory League.fromJson(Map<String, dynamic> json) => _$LeagueFromJson(json);

  /// Ranks 1..promoteCutoff move up; ranks above size-5 move down.
  bool promotes(int rank) => rank <= promoteCutoff;
  bool demotes(int rank) => demoteCutoff > 0 && rank > demoteCutoff;

  /// Next Monday 00:10 UTC, when the week is finalized.
  DateTime get finalizesAt {
    final start = (weekStart ?? DateTime.now().toUtc()).toUtc();
    return DateTime.utc(start.year, start.month, start.day + 7, 0, 10);
  }
}

@freezed
abstract class LeagueStatus with _$LeagueStatus {
  const factory LeagueStatus({@Default(true) bool enabled, League? league}) = _LeagueStatus;

  factory LeagueStatus.fromJson(Map<String, dynamic> json) => _$LeagueStatusFromJson(json);
}

@freezed
abstract class Badge with _$Badge {
  const factory Badge({
    required String slug,
    @Default('') String name,
    @Default('') String description,
    String? nameAr,
    String? nameEn,
    String? descriptionAr,
    String? descriptionEn,
    @Default('🏅') String icon,
    @Default('PLAY') String category,
    @Default(1) int maxLevel,
    @Default(0) int level,
    @Default(0) num value,
    num? nextThreshold,
    DateTime? unlockedAt,
    @Default(0) int xpReward,
  }) = _Badge;

  const Badge._();

  factory Badge.fromJson(Map<String, dynamic> json) => _$BadgeFromJson(json);

  bool get unlocked => level > 0;

  String get art => badgeArt(icon);

  /// The server localizes [name] by request locale, so data cached before a language switch
  /// would stay in the old language; the per-language fields don't.
  String nameFor({required bool arabic}) => (arabic ? nameAr : nameEn)?.nullIfEmpty ?? name;

  String descriptionFor({required bool arabic}) =>
      (arabic ? descriptionAr : descriptionEn)?.nullIfEmpty ?? description;

  /// Progress toward the next level, 0..1.
  double get progress {
    final next = nextThreshold;
    if (next == null || next <= 0) return unlocked ? 1 : 0;
    return (value / next).clamp(0, 1).toDouble();
  }
}

@freezed
abstract class Progress with _$Progress {
  const factory Progress({
    @Default(0) int xp,
    @Default(0) int coins,
    @Default(1) int level,
    @Default(0) int xpIntoLevel,
    @Default(0) int xpForNextLevel,
    Streak? streak,
    LeagueStatus? league,
    @Default(<Badge>[]) List<Badge> badges,
    @Default(0) int badgeCount,
    @Default(0) int badgeTotal,
  }) = _Progress;

  const Progress._();

  factory Progress.fromJson(Map<String, dynamic> json) => _$ProgressFromJson(json);

  /// 0..1 through the current level; 0 when the server sent no level.
  double get levelFraction =>
      xpForNextLevel <= 0 ? 0 : (xpIntoLevel / xpForNextLevel).clamp(0, 1).toDouble();

  bool get hasLevel => xpForNextLevel > 0;
}

@freezed
abstract class Mission with _$Mission {
  const factory Mission({
    required String id,
    required String slug,
    @Default('') String title,
    String? titleAr,
    String? titleEn,
    Map<String, dynamic>? rule,
    @Default(0) int rewardXp,
    @Default(0) int rewardCoins,
    @Default(0) num progress,
    DateTime? completedAt,
  }) = _Mission;

  const Mission._();

  factory Mission.fromJson(Map<String, dynamic> json) => _$MissionFromJson(json);

  bool get done => completedAt != null;

  int get target => (rule?['count'] as num?)?.toInt() ?? (rule?['target'] as num?)?.toInt() ?? 1;

  /// What the mission counts (`rule.metric`).
  String? get metric => rule?['metric'] as String?;

  /// Counted only in rooms (live matches, showdown wins): the party side's to show.
  bool get isPartySide => const {'live_matches', 'showdown_wins'}.contains(metric);

  double get fraction => done ? 1 : (progress / target).clamp(0, 1).toDouble();

  String get emoji => switch (slug) {
    'play-3' => '🎮',
    'perfect-1' => '💯',
    'live-1' => '🎙️',
    'showdown-win' => '⚔️',
    'geo-2' => '🗺️',
    'sports-2' => '⚽',
    'comment-1' => '💬',
    _ => '⭐',
  };
}

/// `GET /daily`.
@freezed
abstract class Daily with _$Daily {
  const factory Daily({
    String? date,
    String? lang,
    QuizCard? quiz,
    String? modeId,
    Map<String, dynamic>? played,
    @Default(<Mission>[]) List<Mission> missions,
  }) = _Daily;

  const Daily._();

  factory Daily.fromJson(Map<String, dynamic> json) => _$DailyFromJson(json);

  bool get isPlayed => played != null;

  /// Next UTC midnight, when the dose and missions reset.
  DateTime get resetsAt {
    final now = DateTime.now().toUtc();
    return DateTime.utc(now.year, now.month, now.day + 1);
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}

/// The art drawn for a badge's server `icon`. The streak is a cat in this app, while the shared
/// badge catalogue (also served to other clients) keeps the flame, so the flame is redrawn here.
String badgeArt(String? icon) {
  final art = (icon == null || icon.isEmpty) ? '🏅' : icon;
  return art.replaceAll('\uFE0F', '') == '🔥' ? '🐈' : art;
}
