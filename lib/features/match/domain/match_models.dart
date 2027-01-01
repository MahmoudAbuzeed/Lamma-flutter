import 'package:freezed_annotation/freezed_annotation.dart';

import '../../play/domain/play_models.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_document.dart';
import 'team_play.dart';

part 'match_models.freezed.dart';
part 'match_models.g.dart';

enum MatchPhase {
  starting('STARTING'),
  roundIntro('ROUND_INTRO'),
  question('QUESTION'),
  locked('LOCKED'),
  reveal('REVEAL'),
  leaderboard('LEADERBOARD'),
  finaleVote('FINALE_VOTE'),
  finaleWager('FINALE_WAGER'),

  /// Aflam: a side names the title, the actor is on stage, the turn's result.
  aflamPick('AFLAM_PICK'),
  aflamAct('AFLAM_ACT'),
  aflamResult('AFLAM_RESULT'),

  /// A game with no quiz: a board in play, and what came of it.
  boardPlay('BOARD_PLAY'),
  boardResult('BOARD_RESULT'),
  podium('PODIUM'),
  ended('ENDED'),
  paused('PAUSED'),
  aborted('ABORTED'),
  unknown('UNKNOWN');

  const MatchPhase(this.wire);

  final String wire;

  static MatchPhase fromWire(String? w) =>
      values.firstWhere((p) => p.wire == w, orElse: () => unknown);

  bool get isOver => this == ended || this == aborted;
}

/// How a player left a match: straight into another game, into another game
/// on a pack the host picks now, out of the room, or back to the lobby because
/// the host ended the game (`match:end`). The lobby under the match screen
/// acts on it.
enum MatchExit { again, change, quit, endedByHost }

/// A player's place in the match (`match:started.players`, standings).
@freezed
abstract class Standing with _$Standing {
  const factory Standing({
    required String userId,
    @Default('') String name,
    String? avatarUrl,
    @Default(0) int score,
    @Default(0) int streak,
    int? rank,
    int? team,
    String? role,
    bool? connected,
    @Default(false) bool eliminated,
    int? correct,
    int? lives,
  }) = _Standing;

  factory Standing.fromJson(Map<String, dynamic> json) => _$StandingFromJson(json);
}

/// `match:started`.
@freezed
abstract class MatchStarted with _$MatchStarted {
  const factory MatchStarted({
    required String matchId,
    required Map<String, dynamic> mode,

    /// Empty for a match with no quiz (Aflam and the board games send `quiz: null`).
    @Default(<String, dynamic>{}) Map<String, dynamic> quiz,
    @Default(<String, dynamic>{}) Map<String, dynamic> rules,
    @Default(<Standing>[]) List<Standing> players,
    @Default(15000) int itemTimeMs,
    String? hostUserId,

    /// Party mode: whether a finale question will follow the last item.
    @Default(false) bool finale,

    /// The resolved level; `rules` and `itemTimeMs` already include it.
    String? difficulty,
  }) = _MatchStarted;

  const MatchStarted._();

  factory MatchStarted.fromJson(Map<String, dynamic> json) => _$MatchStartedFromJson(json);

  String? get quizId => quiz['id'] as String?;
  String get quizTitle => quiz['title'] as String? ?? '';
  String get quizFormat => quiz['format'] as String? ?? '';
  int get itemCount => (quiz['itemCount'] as num?)?.toInt() ?? 0;
  String get modeName => mode['name'] as String? ?? '';
  String? get modeSlug => mode['slug'] as String?;
}

/// `match:phase`.
@freezed
abstract class PhaseInfo with _$PhaseInfo {
  const factory PhaseInfo({
    @Default('STARTING') String phase,
    @Default(0) int phaseSeq,
    int? startedAt,
    int? endsAt,
    @Default(-1) int itemIdx,
    @Default(0) int roundIdx,
    @Default(0) int itemCount,

    /// ABORTED only: the host who stopped the match with `match:end`. Null
    /// when the pause timer aborted it.
    String? endedBy,
  }) = _PhaseInfo;

  const PhaseInfo._();

  factory PhaseInfo.fromJson(Map<String, dynamic> json) => _$PhaseInfoFromJson(json);

  MatchPhase get kind => MatchPhase.fromWire(phase);
}

/// `match:item` (also the `item` block of a snapshot).
@freezed
abstract class MatchItem with _$MatchItem {
  const factory MatchItem({
    required QuizItem item,
    @Default(0) int itemIdx,
    @Default(15000) int timeLimitMs,
    @Default(<PreloadEntry>[]) List<PreloadEntry> preload,
    List<Option>? pool,
    List<Option>? buckets,
    List<Region>? regions,
    ImageBase? image,
    String? mapAssetId,

    /// Party mode: the voted finale question (`itemIdx == itemCount`).
    @Default(false) bool finale,
    String? difficulty,
  }) = _MatchItem;

  factory MatchItem.fromJson(Map<String, dynamic> json) => _$MatchItemFromJson(json);

  const MatchItem._();

  /// The pictures the question is asked with (its own, its choices', the one to tap), as
  /// `NetPicture` links. A picture box's reward is not one of them.
  List<String> get questionPictures {
    final ids = {
      item.prompt.mediaId,
      image?.mediaId,
      for (final o in item.input.options ?? const <Option>[]) o.mediaId,
    };
    return [
      for (final p in preload)
        if (p.kind == 'image' && (ids.contains(p.id) || ids.contains(p.assetId))) ?p.mediaLink,
    ];
  }
}

@freezed
abstract class PlayerReveal with _$PlayerReveal {
  const factory PlayerReveal({
    required String userId,
    Map<String, dynamic>? payload,
    @Default(false) bool isCorrect,
    @Default(0) int ms,
    @Default(0) int points,
    @Default(0) int streak,

    /// Party mode: the confidence pick or finale bet this item was played for.
    int? wager,
  }) = _PlayerReveal;

  factory PlayerReveal.fromJson(Map<String, dynamic> json) => _$PlayerRevealFromJson(json);
}

/// `match:reveal`.
@freezed
abstract class MatchReveal with _$MatchReveal {
  const factory MatchReveal({
    @Default(0) int itemIdx,
    Reveal? correct,
    String? explanation,
    @Default(<PlayerReveal>[]) List<PlayerReveal> perPlayer,

    /// A Teams match: each side's answer. [perPlayer] then holds what every
    /// player suggested, for no points of their own.
    @Default(<TeamReveal>[]) List<TeamReveal> perTeam,
  }) = _MatchReveal;

  const MatchReveal._();

  factory MatchReveal.fromJson(Map<String, dynamic> json) => _$MatchRevealFromJson(json);

  PlayerReveal? forUser(String userId) {
    for (final p in perPlayer) {
      if (p.userId == userId) return p;
    }
    return null;
  }
}

@freezed
abstract class MatchAward with _$MatchAward {
  const factory MatchAward({
    required String key,
    String? userId,
    @Default('') String name,
    dynamic value,
  }) = _MatchAward;

  const MatchAward._();

  factory MatchAward.fromJson(Map<String, dynamic> json) => _$MatchAwardFromJson(json);

  String get emoji => switch (key) {
    'fastest_thumb' => '⚡',
    'sharpshooter' => '🎯',
    'on_fire' => '🐈',
    'team_brain' => '🧠',
    'unheard' => '🗣',
    _ => '🏅',
  };
}

/// `match:podium`.
@freezed
abstract class MatchPodium with _$MatchPodium {
  const factory MatchPodium({
    @Default(<Standing>[]) List<Standing> standings,
    dynamic teams,
    @Default(<MatchAward>[]) List<MatchAward> awards,
    @Default(<String, int>{}) Map<String, int> xp,
    @Default(false) bool recapPending,
  }) = _MatchPodium;

  factory MatchPodium.fromJson(Map<String, dynamic> json) => _$MatchPodiumFromJson(json);
}

/// `match:host_line`.
@freezed
abstract class HostLine with _$HostLine {
  const factory HostLine({
    @Default('') String text,
    @Default('start') String mood,
    String? audioUrl,
  }) = _HostLine;

  factory HostLine.fromJson(Map<String, dynamic> json) => _$HostLineFromJson(json);
}

/// One player's answer as the others see it before the reveal: no verdict
/// (`match:peer_answer`, `match:answers`, the `match:answer` ack `peers`).
@freezed
abstract class PeerAnswer with _$PeerAnswer {
  const factory PeerAnswer({
    required String userId,

    /// Null once answers are closed means the player sent nothing.
    Map<String, dynamic>? payload,
    int? wager,
  }) = _PeerAnswer;

  factory PeerAnswer.fromJson(Map<String, dynamic> json) => _$PeerAnswerFromJson(json);
}

/// One value a player has spent (snapshot `myPicks`). [isCorrect] is null for
/// a value spent in silence and for the item whose answer is not shown yet.
@freezed
abstract class PickRecord with _$PickRecord {
  const factory PickRecord({required int itemIdx, required int pick, bool? isCorrect}) =
      _PickRecord;

  factory PickRecord.fromJson(Map<String, dynamic> json) => _$PickRecordFromJson(json);
}

/// A row of the finale bets once they are shown (`match:finale_wagers`).
@freezed
abstract class FinaleWager with _$FinaleWager {
  const factory FinaleWager({
    required String userId,
    @Default(0) int wager,
    @Default(0) int score,
  }) = _FinaleWager;

  factory FinaleWager.fromJson(Map<String, dynamic> json) => _$FinaleWagerFromJson(json);
}

/// Party finale: the live difficulty vote and, once FINALE_WAGER begins, the
/// chosen difficulty (`match:finale_vote`, `match:finale`, snapshot `finale`).
@freezed
abstract class FinaleState with _$FinaleState {
  const factory FinaleState({
    @Default(<String, int>{}) Map<String, int> tally,
    @Default(0) int voted,
    @Default(0) int total,
    String? difficulty,

    /// Table flow: who voted for what, how many have bet, and every bet once
    /// they are shown (null until then; from then on bets are closed).
    @Default(<String, String>{}) Map<String, String> votes,
    @Default(0) int wagered,
    List<FinaleWager>? wagers,
  }) = _FinaleState;

  const FinaleState._();

  factory FinaleState.fromJson(Map<String, dynamic> json) => _$FinaleStateFromJson(json);

  int count(String difficulty) => tally[difficulty] ?? 0;

  /// What [userId] staked, once the stakes are on the table.
  int? stakeOf(String userId) {
    for (final w in wagers ?? const <FinaleWager>[]) {
      if (w.userId == userId) return w.wager;
    }
    return null;
  }
}

/// `match:bingo_card`.
@freezed
abstract class LiveBingoCard with _$LiveBingoCard {
  const factory LiveBingoCard({
    @Default(5) int size,
    @Default(<String>[]) List<String> cells,
    @Default(<dynamic>[]) List<dynamic> marked,

    /// Completed lines (a count).
    @Default(0) int lines,
  }) = _LiveBingoCard;

  factory LiveBingoCard.fromJson(Map<String, dynamic> json) => _$LiveBingoCardFromJson(json);
}

/// `room:join` ack `match`, `match:resync`, `GET /matches/:id`.
@freezed
abstract class MatchSnapshot with _$MatchSnapshot {
  const factory MatchSnapshot({
    String? matchId,
    @Default('STARTING') String phase,
    @Default(0) int phaseSeq,
    int? questionSeq,
    int? startedAt,
    int? endsAt,
    @Default(-1) int itemIdx,
    @Default(0) int roundIdx,
    @Default(0) int itemCount,
    String? hostUserId,
    String? kind,
    String? quizId,
    String? modeId,
    @Default(<String, dynamic>{}) Map<String, dynamic> rules,
    MatchItem? item,
    MatchReveal? reveal,
    Map<String, dynamic>? myAnswer,
    @Default(<Standing>[]) List<Standing> standings,
    @Default(<Standing>[]) List<Standing> players,
    @Default(15000) int itemTimeMs,
    LiveBingoCard? bingo,
    Map<String, dynamic>? quiz,
    Map<String, dynamic>? mode,
    @Default(<int>[]) List<int> picksUsed,
    FinaleState? finale,
    String? myVote,

    /// Party: this item's pick, or the finale bet once FINALE_WAGER began.
    int? myWager,
    String? difficulty,

    /// The match's event counter; later events carry a higher `seq`.
    int? seq,

    /// Table flow (absent otherwise): who answered the open item, the answers
    /// this player may see, the last item shown with every row, and each value
    /// this player has spent.
    @Default(<String>[]) List<String> answeredIds,

    /// How many answers the item waits for; a player who has left is not one.
    int? total,
    @Default(<PeerAnswer>[]) List<PeerAnswer> peerAnswers,
    MatchReveal? lastReveal,
    List<PickRecord>? myPicks,

    /// The players who left the app during the current item.
    @Default(<String>[]) List<String> leftApp,

    /// An Aflam match: the game as this player may see it.
    Map<String, dynamic>? aflam,

    /// A game with no quiz: the board, and what is left of this player's wait.
    Map<String, dynamic>? board,
    @Default(0) int myFreezeMs,

    /// A Teams match: the two sides, which of them answered the open question,
    /// and what the caller's own side suggested and locked.
    @Default(<dynamic>[]) List<dynamic> teams,
    @Default(<int>[]) List<int> teamsLocked,
    @Default(<PeerAnswer>[]) List<PeerAnswer> teamSuggestions,
    TeamAnswer? teamAnswer,
  }) = _MatchSnapshot;

  const MatchSnapshot._();

  factory MatchSnapshot.fromJson(Map<String, dynamic> json) => _$MatchSnapshotFromJson(json);

  /// Reads a snapshot as the server sends it (`room:join` ack, `match:resync`,
  /// `GET /matches/:id`). The bare item and reveal come with the format extras
  /// and timer at the top level; they are wrapped the way `match:item` and
  /// `match:reveal` arrive so the same models apply.
  factory MatchSnapshot.fromWire(Map<String, dynamic> json) {
    final out = {...json};
    final item = json['item'];
    if (item is Map<String, dynamic> && item['item'] == null) {
      out['item'] = {
        'itemIdx': json['itemIdx'] ?? 0,
        'item': item,
        'timeLimitMs': json['itemTimeMs'] ?? 15000,
        'preload': json['preload'] ?? const <dynamic>[],
        for (final k in ['pool', 'buckets', 'regions', 'image', 'mapAssetId'])
          if (json[k] != null) k: json[k],
        if (json['itemIdx'] != null &&
            json['itemIdx'] == json['itemCount'] &&
            json['finale'] is Map<String, dynamic>) ...{
          'finale': true,
          'difficulty': (json['finale'] as Map<String, dynamic>)['difficulty'],
        },
      };
    }
    final reveal = json['reveal'];
    if (reveal is Map<String, dynamic> &&
        reveal['correct'] == null &&
        reveal['perPlayer'] == null) {
      // A Teams snapshot has the answers of the reveal beside the right one.
      final teams = json['teamReveal'];
      out['reveal'] = {
        'itemIdx': json['itemIdx'] ?? 0,
        'correct': reveal,
        if (teams is Map<String, dynamic>) ...teams,
      };
    }
    return MatchSnapshot.fromJson(out);
  }

  MatchPhase get phaseKind => MatchPhase.fromWire(phase);
}
