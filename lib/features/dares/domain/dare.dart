import 'package:freezed_annotation/freezed_annotation.dart';

import '../../games/domain/game.dart';
import '../../quiz/domain/quiz_card.dart';

part 'dare.freezed.dart';
part 'dare.g.dart';

/// What an answer did to the score it was dared with.
enum DareOutcome { beaten, kept, tied }

@freezed
abstract class DarePlayer with _$DarePlayer {
  const factory DarePlayer({required String id, @Default('') String name, String? avatarUrl}) =
      _DarePlayer;

  factory DarePlayer.fromJson(Map<String, dynamic> json) => _$DarePlayerFromJson(json);
}

@freezed
abstract class DareMode with _$DareMode {
  const factory DareMode({required String id, @Default('') String slug, @Default('') String name}) =
      _DareMode;

  factory DareMode.fromJson(Map<String, dynamic> json) => _$DareModeFromJson(json);
}

/// One go at the round of a dare. [user] is absent on the player's own.
@freezed
abstract class DareAnswer with _$DareAnswer {
  const factory DareAnswer({
    DarePlayer? user,
    @Default(0) int score,
    @Default(0) int correct,
    @Default(0) int total,
    @JsonKey(unknownEnumValue: DareOutcome.kept) @Default(DareOutcome.kept) DareOutcome outcome,
  }) = _DareAnswer;

  factory DareAnswer.fromJson(Map<String, dynamic> json) => _$DareAnswerFromJson(json);
}

/// «ابعت تحدّي»: a round one player finished, kept for a day behind a link. Whoever opens it
/// plays the same round once, and both scores show (`/dares`, contracts 0.47.0).
@freezed
abstract class Dare with _$Dare {
  const factory Dare({
    required String code,
    required String link,
    required DarePlayer from,
    required DateTime expiresAt,

    /// I sent it.
    @Default(false) bool mine,

    /// What it is played on: a quiz in [mode], or a game with no quiz ([gameKey]). Both are
    /// null once the quiz was taken down.
    QuizCard? quiz,
    @JsonKey(name: 'game') String? gameKey,
    DareMode? mode,
    String? difficulty,
    @Default(0) int score,
    @Default(0) int correct,
    @Default(0) int total,

    /// The day is up, or there is nothing left to play.
    @Default(false) bool over,
    DareAnswer? myAnswer,

    /// The best first; only for whoever sent it or has played it.
    @Default(<DareAnswer>[]) List<DareAnswer> answers,
  }) = _Dare;

  const Dare._();

  factory Dare.fromJson(Map<String, dynamic> json) => _$DareFromJson(json);

  /// The game of the shelf it was made on, if it was one.
  GameKey? get game => GameKey.of(gameKey) ?? GameKey.ofTags(quiz?.tags ?? const []);

  /// A game this build cannot play (a newer app sent it).
  bool get unknownGame => quiz == null && gameKey != null && GameKey.of(gameKey)?.board == null;

  bool get canPlay =>
      !mine && !over && myAnswer == null && !unknownGame && (quiz != null || gameKey != null);
}

/// A dare just made, to be sent.
@freezed
abstract class SentDare with _$SentDare {
  const factory SentDare({
    required String code,
    required String link,
    required DateTime expiresAt,
  }) = _SentDare;

  factory SentDare.fromJson(Map<String, dynamic> json) => _$SentDareFromJson(json);
}
