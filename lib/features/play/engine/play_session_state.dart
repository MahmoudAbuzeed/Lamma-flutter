import 'package:freezed_annotation/freezed_annotation.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/answer_payload.dart';
import '../domain/play_models.dart';

part 'play_session_state.freezed.dart';

@freezed
abstract class PlayArgs with _$PlayArgs {
  const factory PlayArgs({
    required String quizId,
    required String modeRef,
    @Default(PlayContext.solo) PlayContext context,
    String? packId,
    @Default(PlayDifficulty.medium) PlayDifficulty difficulty,

    /// Picked before the play starts, for every question of it.
    @Default(AnswerWay.choices) AnswerWay answerWay,

    /// The dare whose round this is: the server hands out its questions, and this play
    /// answers it.
    String? dare,
  }) = _PlayArgs;

  const PlayArgs._();

  /// Whether [item] is answered by typing in this play: a typed question always, a choice
  /// question of words when the player picked typing.
  bool types(QuizItem item) =>
      item.input.kind.isText || (answerWay == AnswerWay.typing && typableChoices(item));
}

enum PlayStatus { loading, ready, running, finished, submitting, submitted, error }

enum StopReason { none, eliminated, suddenDeath, timeUp, bingo, gaveUp, completed }

/// Within a running play: taking answers, or holding on the last verdict for a beat.
enum PlayPhase { question, reveal }

/// What leaving the app during a play cost, for the screen to say on return.
enum LeftAppCost {
  none,

  /// Per-item timer: the open question was lost, as if its time ran out.
  questionLost,

  /// One clock for the whole quiz: the play is kept off the leaderboard.
  unranked,
}

/// One recorded answer.
@freezed
abstract class ItemAnswer with _$ItemAnswer {
  const factory ItemAnswer({
    required AnswerPayload payload,
    required int latencyMs,

    /// null = unknown until the server answers (slider, point_map).
    bool? correct,

    /// Given up with «معرفش» rather than answered or timed out.
    @Default(false) bool passed,

    /// What the player typed for a choice question, shown on its card.
    String? typed,
    @Default(0) int points,
    int? wager,
    String? revealMediaId,
    Reveal? reveal,
    double? closeness,

    /// The fact that comes with the answer; the document a play starts from never has it.
    String? explanation,
  }) = _ItemAnswer;
}

@freezed
abstract class PlaySessionState with _$PlaySessionState {
  const factory PlaySessionState({
    @Default(PlayStatus.loading) PlayStatus status,
    QuizDetail? detail,
    Mode? mode,
    @Default(<QuizItem>[]) List<QuizItem> items,
    @Default(0) int seed,
    @Default(0) int currentIndex,
    @Default(<String, ItemAnswer>{}) Map<String, ItemAnswer> answers,
    @Default(<String>{}) Set<String> wrongAttempts,
    int? livesLeft,
    @Default(0) int streak,
    @Default(0) int localScore,
    @Default(<String>{}) Set<String> hintsRevealed,
    DateTime? startedAt,
    DateTime? deadline,
    DateTime? itemShownAt,
    @Default(StopReason.none) StopReason stopReason,
    BingoCard? bingo,
    @Default(<String>{}) Set<String> bingoMarked,
    int? pendingWager,
    PlayResult? result,
    Object? error,
    PlayRequest? lastRequest,

    /// The play could not connect and waits in the outbox to be sent later.
    @Default(false) bool queued,
    @Default(PlayPhase.question) PlayPhase phase,

    /// When the current reveal hold began; a clock that stands still freezes on it.
    DateTime? revealStartedAt,

    /// The reveal stays until the player moves on, and no clock runs through it.
    @Default(false) bool awaitingNext,

    /// What the play ends with once the player moves on from a fatal answer.
    @Default(StopReason.none) StopReason pendingStop,

    /// Time spent on answered questions waiting for the player; no part of the play's time.
    @Default(0) int heldMs,
    String? lastAnsweredId,

    /// The level this play runs at (random already drawn) and the mode's rules under it.
    DifficultyLevel? difficulty,
    ModeRules? effectiveRules,

    /// The app went to the background while a question was open; sent as `leftApp`.
    @Default(false) bool leftApp,

    /// When the app last went to the background mid-play; null while it is on screen.
    DateTime? awaySince,
  }) = _PlaySessionState;

  const PlaySessionState._();

  ModeRules get rules => effectiveRules ?? mode?.parsed ?? ModeRules.defaults;

  QuizDocument? get doc => detail?.doc;

  QuizItem? get currentItem =>
      items.isEmpty ? null : items[currentIndex.clamp(0, items.length - 1)];

  bool get isRunning => status == PlayStatus.running;

  /// One item at a time: MULTIPLE_CHOICE, SLIDESHOW, a CLASSIC quiz of questions, and a
  /// PICTURE_BOX of choices (each clue asked on its own, its picture shown once answered).
  bool get isPaged {
    final format = detail?.card.format;
    if (format == null) return false;
    if (format.isPaged) return true;
    return switch (format) {
      QuizFormat.classic => doc?.settings.paged ?? false,
      QuizFormat.pictureBox => items.isNotEmpty && !items.any((i) => i.input.kind.isText),
      _ => false,
    };
  }

  /// «فين ده؟»: every question is a place to put a pin on.
  bool get isPinGame => items.isNotEmpty && items.every((i) => i.input.kind == InputKind.pointMap);

  /// An answered question stays on screen until the player moves on.
  bool get waitsForPlayer => isPaged || isPinGame;

  /// The item on screen while it is still open, as the only typed candidate of a paged quiz.
  List<String> get currentOpenIds {
    final cur = currentItem;
    return cur == null || isAnswered(cur.id) ? const [] : [cur.id];
  }

  bool get isRevealing => phase == PlayPhase.reveal;

  /// Answers are taken only while a question is open, never during the reveal hold.
  bool get canAnswer => isRunning && phase == PlayPhase.question;

  /// The clock stands still: under a per-item timer through any hold, and under any clock
  /// while the hold waits for the player.
  DateTime? get clockFrozenAt =>
      isRevealing && (awaitingNext || perItemTimeMs != null) ? revealStartedAt : null;

  /// Moving on from the answered question ends the play: it was the last one, or fatal.
  bool get nextEndsPlay => awaitingNext && (pendingStop != StopReason.none || allAnswered);

  ItemAnswer? get lastAnswer => lastAnsweredId == null ? null : answers[lastAnsweredId];

  int get answeredCount => answers.length;

  int get correctCount => answers.values.where((a) => a.correct == true).length;

  int get scoredTotal => items.where((i) => !i.extra).length;

  bool isAnswered(String itemId) => answers.containsKey(itemId);

  /// Unanswered items in play order; forced order narrows to the current one.
  List<String> get openItemIds {
    if (rules.order == OrderKind.forced) return currentOpenIds;
    return [
      for (final i in items)
        if (!isAnswered(i.id)) i.id,
    ];
  }

  bool get allAnswered => items.every((i) => isAnswered(i.id));

  /// How long the clock runs, in seconds: the whole quiz, or each question
  /// under a per-item timer; null without a clock. The quiz's own limit wins
  /// over the mode's, and the level scales it the same way.
  int? get clockSeconds {
    final docLimit = doc?.settings.timeLimitSec;
    return switch (rules.timer.kind) {
      TimerKind.quiz =>
        docLimit == null
            ? rules.timer.seconds
            : scaleSeconds(docLimit, difficulty ?? DifficultyLevel.medium),
      TimerKind.perItem => rules.timer.seconds,
      TimerKind.none => null,
    };
  }

  /// Per-item budget in ms for the scorer; null with a whole-quiz timer.
  int? get perItemTimeMs =>
      rules.timer.kind == TimerKind.perItem ? rules.timer.seconds * 1000 : null;

  bool get hintsAllowed => (doc?.settings.showHints ?? true) && rules.hints != HintsKind.never;

  bool get isWagerMode => rules.wager.enabled;

  /// Wager range for the next item: `[min, min(max, max(score, min))]`.
  (int, int) get wagerRange {
    final w = rules.wager;
    final hi = w.max < (localScore > w.min ? localScore : w.min)
        ? w.max
        : (localScore > w.min ? localScore : w.min);
    return (w.min, hi);
  }
}
