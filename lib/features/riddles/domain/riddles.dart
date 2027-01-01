import 'package:freezed_annotation/freezed_annotation.dart';

import '../../play/domain/play_models.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_document.dart';

part 'riddles.freezed.dart';
part 'riddles.g.dart';

/// Where a night stands: shut, tonight's, or an earlier one that can still be played for half.
enum NightState { locked, open, late, unknown }

/// How a night is asked.
enum RiddleKind {
  /// Four rhymed lines and four choices.
  verse,

  /// A covered photo whose tiles lift, and four choices.
  hidden,

  /// A photo of a place and a pin on the globe.
  where,
  unknown,
}

/// The month of riddles as this player stands in it (`GET /riddles`, contracts 0.44.0). With no
/// [season] there is nothing to show.
@freezed
abstract class RiddleMonth with _$RiddleMonth {
  const factory RiddleMonth({
    RiddleSeason? season,
    @Default(<RiddleNight>[]) List<RiddleNight> nights,
    @Default(RiddleTotals()) RiddleTotals me,

    /// How far the phone's clock is ahead of the server's.
    @JsonKey(includeFromJson: false, includeToJson: false) @Default(Duration.zero) Duration skew,
  }) = _RiddleMonth;

  const RiddleMonth._();

  factory RiddleMonth.fromJson(Map<String, dynamic> json) => _$RiddleMonthFromJson(json);

  /// Tonight's riddle; null before the first night and after the last.
  RiddleNight? get tonight {
    final n = season?.tonight ?? 0;
    return n == 0 ? null : nights.where((x) => x.night == n).firstOrNull;
  }

  /// A moment of the server's, as the phone's clock will show it: a countdown reads that clock.
  DateTime onThisPhone(DateTime at) => at.toUtc().add(skew);
}

@freezed
abstract class RiddleSeason with _$RiddleSeason {
  const factory RiddleSeason({
    required String slug,
    required String title,
    required DateTime firstOpensAt,
    @Default('ar-EG') String lang,
    @Default(30) int nights,

    /// The night open now; 0 before the first and after the last.
    @Default(0) int tonight,
    @Default(false) bool finished,
    DateTime? nextOpensAt,
    @Default(100) int maxPoints,
    @Default(0) int serverNow,
  }) = _RiddleSeason;

  const RiddleSeason._();

  factory RiddleSeason.fromJson(Map<String, dynamic> json) => _$RiddleSeasonFromJson(json);

  bool get started => tonight > 0 || finished;
}

@freezed
abstract class RiddleNight with _$RiddleNight {
  const factory RiddleNight({
    required int night,
    @JsonKey(unknownEnumValue: NightState.unknown) @Default(NightState.locked) NightState state,

    /// Null while the night is shut: what kind it is stays a surprise.
    @JsonKey(unknownEnumValue: RiddleKind.unknown) RiddleKind? kind,
    RiddleScore? answer,
  }) = _RiddleNight;

  const RiddleNight._();

  factory RiddleNight.fromJson(Map<String, dynamic> json) => _$RiddleNightFromJson(json);

  bool get isOpen => state == NightState.open || state == NightState.late;
}

/// What the player's answer to a night got.
@freezed
abstract class RiddleScore with _$RiddleScore {
  const factory RiddleScore({
    @Default(false) bool isCorrect,
    @Default(0) int points,
    @Default(false) bool late,
  }) = _RiddleScore;

  factory RiddleScore.fromJson(Map<String, dynamic> json) => _$RiddleScoreFromJson(json);
}

@freezed
abstract class RiddleTotals with _$RiddleTotals {
  const factory RiddleTotals({@Default(0) int points, @Default(0) int solved}) = _RiddleTotals;

  factory RiddleTotals.fromJson(Map<String, dynamic> json) => _$RiddleTotalsFromJson(json);
}

/// One open night (`GET /riddles/{night}`): a document of one question, without its answer
/// until the player has given theirs.
@freezed
abstract class Riddle with _$Riddle {
  const factory Riddle({
    required int night,
    required QuizDocument doc,
    @JsonKey(unknownEnumValue: RiddleKind.unknown) @Default(RiddleKind.unknown) RiddleKind kind,
    @Default('ar-EG') String lang,
    @Default(false) bool late,
    @Default(<PreloadEntry>[]) List<PreloadEntry> preload,
    RiddleResult? answer,
  }) = _Riddle;

  const Riddle._();

  factory Riddle.fromJson(Map<String, dynamic> json) => _$RiddleFromJson(json);

  QuizItem? get item => doc.items.firstOrNull;

  /// The night's photo; null for a riddle of words.
  PreloadEntry? get photo {
    final id = item?.prompt.mediaId;
    return id == null ? null : preload.where((p) => p.id == id).firstOrNull;
  }
}

/// How a night ended (`POST /riddles/{night}/answer`).
@freezed
abstract class RiddleResult with _$RiddleResult {
  const factory RiddleResult({
    @Default(false) bool isCorrect,
    @Default(0) int points,
    @Default(false) bool late,
    Map<String, dynamic>? payload,
    Reveal? reveal,

    /// The answer in words.
    @Default('') String answer,
    String? emoji,
    String? fact,
  }) = _RiddleResult;

  factory RiddleResult.fromJson(Map<String, dynamic> json) => _$RiddleResultFromJson(json);
}

/// One line of a table (`GET /riddles/table`); players level on points share a [rank].
@freezed
abstract class RiddleRow with _$RiddleRow {
  const factory RiddleRow({
    required RiddlePlayer user,
    @Default(0) int points,
    @Default(0) int solved,
    @Default(0) int rank,
  }) = _RiddleRow;

  factory RiddleRow.fromJson(Map<String, dynamic> json) => _$RiddleRowFromJson(json);
}

@freezed
abstract class RiddlePlayer with _$RiddlePlayer {
  const factory RiddlePlayer({required String id, @Default('') String name, String? avatarUrl}) =
      _RiddlePlayer;

  factory RiddlePlayer.fromJson(Map<String, dynamic> json) => _$RiddlePlayerFromJson(json);
}
