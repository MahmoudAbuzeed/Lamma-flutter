import 'package:freezed_annotation/freezed_annotation.dart';

import 'social_models.dart';

part 'head_to_head.freezed.dart';
part 'head_to_head.g.dart';

/// The tally between me and one player, from my side (handoff 12.2).
@freezed
abstract class HeadToHeadRecord with _$HeadToHeadRecord {
  const factory HeadToHeadRecord({
    @Default(0) int played,
    @Default(0) int wins,
    @Default(0) int losses,
    @Default(0) int draws,

    /// Matches the two of us finished on the same team: a win or loss for neither.
    @Default(0) int together,
    DateTime? lastPlayedAt,
  }) = _HeadToHeadRecord;

  factory HeadToHeadRecord.fromJson(Map<String, dynamic> json) => _$HeadToHeadRecordFromJson(json);
}

/// A reset one of the two agreed to and the other has not answered yet.
@freezed
abstract class HeadToHeadReset with _$HeadToHeadReset {
  const factory HeadToHeadReset({
    required String requestedBy,
    @Default(false) bool byMe,
    DateTime? requestedAt,
    DateTime? expiresAt,
  }) = _HeadToHeadReset;

  factory HeadToHeadReset.fromJson(Map<String, dynamic> json) => _$HeadToHeadResetFromJson(json);
}

/// My record against [user], counted from [since] (null: from our first match).
@freezed
abstract class HeadToHead with _$HeadToHead {
  const factory HeadToHead({
    required Friend user,
    @Default(HeadToHeadRecord()) HeadToHeadRecord record,
    DateTime? since,
    @Default(0) int resets,
    HeadToHeadReset? reset,
  }) = _HeadToHead;

  const HeadToHead._();

  factory HeadToHead.fromJson(Map<String, dynamic> json) => _$HeadToHeadFromJson(json);

  /// The other player asked for a reset and waits for my answer.
  bool get asksMe => reset != null && !reset!.byMe;

  /// I asked and wait for theirs.
  bool get waitsForThem => reset?.byMe ?? false;
}

/// How one match went for me. A value this build does not know reads as [other].
enum HeadToHeadOutcome {
  win,
  loss,
  draw,
  together,
  other;

  static HeadToHeadOutcome parse(String? wire) => switch (wire) {
    'WIN' => win,
    'LOSS' => loss,
    'DRAW' => draw,
    'TOGETHER' => together,
    _ => other,
  };
}

/// One player's line in a match the two of us finished.
@freezed
abstract class HeadToHeadSide with _$HeadToHeadSide {
  const factory HeadToHeadSide({@Default(0) int score, @Default(0) int rank, int? team}) =
      _HeadToHeadSide;

  factory HeadToHeadSide.fromJson(Map<String, dynamic> json) => _$HeadToHeadSideFromJson(json);
}

/// One match behind the record. [quiz] is null for a game with no quiz (Aflam).
@freezed
abstract class HeadToHeadGame with _$HeadToHeadGame {
  const factory HeadToHeadGame({
    required String matchId,
    DateTime? endedAt,
    @Default('') String outcome,
    Map<String, dynamic>? mode,
    Map<String, dynamic>? quiz,
    @Default(HeadToHeadSide()) HeadToHeadSide me,
    @Default(HeadToHeadSide()) HeadToHeadSide them,
    @Default(2) int players,
  }) = _HeadToHeadGame;

  const HeadToHeadGame._();

  factory HeadToHeadGame.fromJson(Map<String, dynamic> json) => _$HeadToHeadGameFromJson(json);

  HeadToHeadOutcome get result => HeadToHeadOutcome.parse(outcome);

  /// What was played: the quiz, or the mode for a game that has none.
  String get title => (quiz?['title'] as String?) ?? (mode?['name'] as String?) ?? '';

  /// The mode's name when [title] is the quiz.
  String? get modeName => quiz == null ? null : mode?['name'] as String?;
}
