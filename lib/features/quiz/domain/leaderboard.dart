import 'package:freezed_annotation/freezed_annotation.dart';

part 'leaderboard.freezed.dart';
part 'leaderboard.g.dart';

@freezed
abstract class Leaderboard with _$Leaderboard {
  const factory Leaderboard({
    String? modeId,
    @Default(<LeaderboardEntry>[]) List<LeaderboardEntry> entries,
    LeaderboardMe? me,
  }) = _Leaderboard;

  factory Leaderboard.fromJson(Map<String, dynamic> json) => _$LeaderboardFromJson(json);
}

@freezed
abstract class LeaderboardEntry with _$LeaderboardEntry {
  const factory LeaderboardEntry({
    required int rank,
    required String userId,
    @Default('') String name,
    String? username,
    String? avatarUrl,
    @Default(0) int bestScore,
    int? bestTimeMs,
    String? country,
  }) = _LeaderboardEntry;

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) => _$LeaderboardEntryFromJson(json);
}

@freezed
abstract class LeaderboardMe with _$LeaderboardMe {
  const factory LeaderboardMe({int? rank, @Default(0) int bestScore, int? bestTimeMs}) =
      _LeaderboardMe;

  factory LeaderboardMe.fromJson(Map<String, dynamic> json) => _$LeaderboardMeFromJson(json);
}
