import 'package:freezed_annotation/freezed_annotation.dart';

part 'bank.freezed.dart';
part 'bank.g.dart';

/// Where a player stands in a topic: a quiz whose questions are a pool the server deals a
/// round from (`QuizCard.drawCount`). It comes as `bank` on `GET /quizzes/:id` and on a play's
/// result, and as the rows of `GET /me/bank-progress` (the only ones that carry [quizId]
/// and [rounds]).
@freezed
abstract class BankState with _$BankState {
  const factory BankState({
    String? quizId,

    /// The round the server holds open for this player; the same one comes back on every
    /// fetch until a play is submitted for it. Null without an account or once [finished].
    String? drawId,

    /// Questions in a round.
    @Default(0) int drawCount,

    /// Questions in the whole pool.
    @Default(0) int total,

    /// Distinct questions of the pool this player has been shown.
    @Default(0) int seen,
    @Default(0) int rounds,
    @Default(0) int roundsLeft,

    /// Every question was shown as often as the server allows: no round is left to deal.
    @Default(false) bool finished,
  }) = _BankState;

  const BankState._();

  factory BankState.fromJson(Map<String, dynamic> json) => _$BankStateFromJson(json);

  bool get started => seen > 0;

  /// Share of the pool seen, 0..1.
  double get fraction => total <= 0 ? 0 : (seen / total).clamp(0.0, 1.0);
}

/// A topic with no round left for this player. The server answers such a topic without a
/// document, and the play has its own screen for it.
class TopicFinished implements Exception {
  const TopicFinished();

  @override
  String toString() => 'TopicFinished';
}
