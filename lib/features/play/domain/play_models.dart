import 'package:freezed_annotation/freezed_annotation.dart';

import '../../quiz/domain/bank.dart';
import '../../quiz/domain/quiz_card.dart';
import 'answer_payload.dart';

part 'play_models.freezed.dart';
part 'play_models.g.dart';

enum PlayContext { solo, daily, pack }

/// `POST /quizzes/:id/plays`.
class PlayRequest {
  const PlayRequest({
    required this.version,
    required this.modeId,
    required this.durationMs,
    required this.finished,
    required this.answers,
    this.context = PlayContext.solo,
    this.gaveUp = false,
    this.leftApp = false,
    this.packId,
    this.cardSeed,
    this.difficulty,
    this.dare,
  });

  final int version;
  final String modeId;
  final int durationMs;
  final bool finished;
  final bool gaveUp;

  /// The app went to the background while a question was open.
  final bool leftApp;
  final PlayContext context;
  final String? packId;
  final String? cardSeed;

  /// The resolved level (`EASY | MEDIUM | HARD`); absent means MEDIUM.
  final String? difficulty;

  /// The code of the dare this play answers.
  final String? dare;
  final List<PlayAnswer> answers;

  Map<String, dynamic> toJson() => {
    'version': version,
    'modeId': modeId,
    'durationMs': durationMs,
    'finished': finished,
    if (gaveUp) 'gaveUp': true,
    if (leftApp) 'leftApp': true,
    'context': context.name.toUpperCase(),
    if (packId != null) 'packId': packId,
    if (cardSeed != null) 'cardSeed': cardSeed,
    if (difficulty != null) 'difficulty': difficulty,
    if (dare != null) 'dare': dare,
    'answers': answers.map((a) => a.toJson()).toList(),
  };
}

class PlayAnswer {
  const PlayAnswer({
    required this.itemId,
    required this.payload,
    required this.latencyMs,
    this.wager,
  });

  final String itemId;
  final AnswerPayload payload;
  final int latencyMs;
  final int? wager;

  Map<String, dynamic> toJson() => {
    'itemId': itemId,
    'payload': payload.toJson(),
    'latencyMs': latencyMs,
    if (wager != null) 'wager': wager,
  };
}

/// What the server reveals for an item (flat; fields depend on `input.kind`).
@freezed
abstract class Reveal with _$Reveal {
  const factory Reveal({
    String? text,
    String? optionId,
    dynamic value,
    String? regionId,
    String? emoji,
    String? bucketId,
    int? orderIndex,
    Map<String, dynamic>? point,
    String? mediaId,
  }) = _Reveal;

  const Reveal._();

  factory Reveal.fromJson(Map<String, dynamic> json) => _$RevealFromJson(json);

  double? get lat => (point?['lat'] as num?)?.toDouble();
  double? get lng => (point?['lng'] as num?)?.toDouble();

  /// `📍 30.04, 31.24` for a point reveal, else null.
  String? get pointText {
    final la = lat;
    final ln = lng;
    if (la == null || ln == null) return null;
    return '📍 ${la.toStringAsFixed(2)}, ${ln.toStringAsFixed(2)}';
  }
}

@freezed
abstract class PerItemResult with _$PerItemResult {
  const factory PerItemResult({
    required String itemId,
    @Default(0) int points,
    @Default(false) bool isCorrect,
    double? closeness,
    @Default(0) int streak,
    Reveal? reveal,
    Map<String, dynamic>? payload,
    String? explanation,
  }) = _PerItemResult;

  factory PerItemResult.fromJson(Map<String, dynamic> json) => _$PerItemResultFromJson(json);
}

@freezed
abstract class ProgressDelta with _$ProgressDelta {
  const factory ProgressDelta({
    Map<String, dynamic>? streak,
    @Default(<dynamic>[]) List<dynamic> missions,
    Map<String, dynamic>? level,
  }) = _ProgressDelta;

  const ProgressDelta._();

  factory ProgressDelta.fromJson(Map<String, dynamic> json) => _$ProgressDeltaFromJson(json);

  int get currentStreak => (streak?['currentStreak'] as num?)?.toInt() ?? 0;

  /// The level this play took the player to, when it crossed into a new one. Badge rewards
  /// are paid after the play is answered, so the level read since ([latest]) counts when it
  /// is the higher one: it is the level the rest of the app shows.
  int? levelReached({int? latest}) {
    final after = (level?['level'] as num?)?.toInt();
    final before = (level?['previousLevel'] as num?)?.toInt();
    if (after == null || before == null) return null;
    final now = latest != null && latest > after ? latest : after;
    return now > before ? now : null;
  }

  bool get isNewDay => streak?['isNewDay'] == true;
  bool get freezeApplied => streak?['freezeApplied'] == true;

  List<Map<String, dynamic>> get completedMissions =>
      missions.whereType<Map<String, dynamic>>().toList();
}

@freezed
abstract class BingoResult with _$BingoResult {
  const factory BingoResult({
    @Default(5) int size,
    @Default(<dynamic>[]) List<dynamic> cells,
    @Default(<dynamic>[]) List<dynamic> marked,

    /// Completed lines (a count).
    @Default(0) int lines,
    int? bingoAtItem,
    @Default(0) int bonus,
  }) = _BingoResult;

  factory BingoResult.fromJson(Map<String, dynamic> json) => _$BingoResultFromJson(json);
}

/// `POST /quizzes/:id/plays` response.
@freezed
abstract class PlayResult with _$PlayResult {
  const factory PlayResult({
    required String playId,
    @Default(0) int score,
    @Default(0) int maxScore,
    @Default(0) int correct,
    @Default(0) int total,
    @Default(0) int bestStreak,
    @Default(0) int xpAwarded,
    int? rank,
    @Default(<PerItemResult>[]) List<PerItemResult> perItem,
    ProgressDelta? progress,
    BingoResult? bingo,

    /// A topic's play: where the player stands once this round is counted.
    BankState? bank,

    /// This round can be sent to a friend to beat.
    @Default(false) bool canDare,
  }) = _PlayResult;

  const PlayResult._();

  factory PlayResult.fromJson(Map<String, dynamic> json) => _$PlayResultFromJson(json);

  double get pct => maxScore == 0 ? 0 : (score / maxScore).clamp(0, 1);
  bool get isPerfect => total > 0 && correct == total;

  PerItemResult? forItem(String itemId) {
    for (final p in perItem) {
      if (p.itemId == itemId) return p;
    }
    return null;
  }
}

/// `POST /quizzes/:id/check` response.
@freezed
abstract class CheckResult with _$CheckResult {
  const factory CheckResult({
    @Default(false) bool isCorrect,
    @Default(0) double closeness,
    Reveal? reveal,
    String? explanation,
  }) = _CheckResult;

  factory CheckResult.fromJson(Map<String, dynamic> json) => _$CheckResultFromJson(json);
}

/// `GET /quizzes/:id/bingo-card`.
@freezed
abstract class BingoCard with _$BingoCard {
  const factory BingoCard({
    required String cardSeed,
    @Default(5) int size,
    @Default(<BingoCell>[]) List<BingoCell> cells,
    @Default(0) int lineBonus,
  }) = _BingoCard;

  factory BingoCard.fromJson(Map<String, dynamic> json) => _$BingoCardFromJson(json);
}

@freezed
abstract class BingoCell with _$BingoCell {
  const factory BingoCell({required String id, String? text, String? mediaId}) = _BingoCell;

  factory BingoCell.fromJson(Map<String, dynamic> json) => _$BingoCellFromJson(json);
}

/// `GET /me/plays` row.
@freezed
abstract class PlayHistoryEntry with _$PlayHistoryEntry {
  const factory PlayHistoryEntry({
    required String id,
    String? quizId,
    String? modeId,
    @Default(0) int score,
    @Default(0) int maxScore,
    @Default(0) int correct,
    @Default(0) int total,
    @Default(false) bool finished,
    int? durationMs,
    DateTime? createdAt,
    QuizCard? quiz,
    Map<String, dynamic>? mode,
  }) = _PlayHistoryEntry;

  factory PlayHistoryEntry.fromJson(Map<String, dynamic> json) => _$PlayHistoryEntryFromJson(json);
}
