import 'package:freezed_annotation/freezed_annotation.dart';

part 'aflam_models.freezed.dart';
part 'aflam_models.g.dart';

/// The official mode's slug: `room:start` and the room's `nextModeId` name it so.
const String aflamModeRef = 'aflam';

/// What the host may choose for a game (`contracts/schemas/room-settings.schema.json`).
const int aflamDefaultTarget = 10;
const int aflamDefaultActSeconds = 120;
const List<int> aflamTargets = [3, 5, 10, 15];
const List<int> aflamActSeconds = [60, 90, 120, 180];

/// The fewest players a game needs: two on each side.
const int aflamMinPlayers = 4;

/// What a player does in the turn on stage.
enum AflamPart {
  /// Acts the title on camera, without a word.
  actor,

  /// On the actor's side: has to say the title.
  guesser,

  /// On the other side: named the title, so knows it.
  picker,

  /// A spectator, or a player before the first turn.
  watcher,
}

/// A title on offer to the side that names one (`match:aflam_suggestions`).
@freezed
abstract class AflamTitle with _$AflamTitle {
  const factory AflamTitle({
    required String id,
    required String title,
    @Default('film') String kind,
    String? origin,
  }) = _AflamTitle;

  factory AflamTitle.fromJson(Map<String, dynamic> json) => _$AflamTitleFromJson(json);
}

/// What the guessers may know about the title on stage.
@freezed
abstract class AflamHint with _$AflamHint {
  const factory AflamHint({@Default('film') String kind, String? origin, @Default(0) int words}) =
      _AflamHint;

  factory AflamHint.fromJson(Map<String, dynamic> json) => _$AflamHintFromJson(json);
}

/// The title on stage, as the actor and the side that named it get it
/// (`match:aflam_secret`). Nobody else holds one before the result.
@freezed
abstract class AflamSecret with _$AflamSecret {
  const factory AflamSecret({
    required String title,
    @Default(-1) int turnIdx,
    @Default('film') String kind,
    String? origin,
    String? pickedBy,

    /// `list`, `typed`, or `auto` when nobody picked in time.
    @Default('list') String source,
  }) = _AflamSecret;

  factory AflamSecret.fromJson(Map<String, dynamic> json) => _$AflamSecretFromJson(json);
}

/// How a turn ended (`match:phase AFLAM_RESULT`).
@freezed
abstract class AflamResult with _$AflamResult {
  const factory AflamResult({
    /// Null when the turn was forfeited before a title was named.
    String? title,
    String? kind,
    String? origin,
    String? source,
    String? pickedBy,

    /// `guessed` (one point), `timeout`, `passed` or `forfeit`.
    @Default('timeout') String outcome,
    String? guessedBy,

    /// Time on stage.
    @Default(0) int ms,

    /// The host put the result right.
    @Default(false) bool corrected,
    String? overriddenBy,
  }) = _AflamResult;

  const AflamResult._();

  factory AflamResult.fromJson(Map<String, dynamic> json) => _$AflamResultFromJson(json);

  bool get guessed => outcome == 'guessed';

  /// A forfeited turn cannot be corrected.
  bool get forfeit => outcome == 'forfeit';
}

/// A typed guess that was wrong, shown to the room.
@freezed
abstract class AflamGuess with _$AflamGuess {
  const factory AflamGuess({required String userId, required String text}) = _AflamGuess;
}

/// A finished turn, in the winner screen's list (`match:podium.aflam.turns`).
@freezed
abstract class AflamTurnRecord with _$AflamTurnRecord {
  const factory AflamTurnRecord({
    @Default(0) int turnIdx,
    @Default(0) int team,
    String? actorUserId,
    String? title,
    String? outcome,
    String? guessedBy,
    @Default(0) int ms,
  }) = _AflamTurnRecord;

  const AflamTurnRecord._();

  factory AflamTurnRecord.fromJson(Map<String, dynamic> json) => _$AflamTurnRecordFromJson(json);

  bool get guessed => outcome == 'guessed';
}

/// An Aflam game as this player may see it. It is built only from what the
/// server sent: the title is here when the server gave it to this player.
@freezed
abstract class AflamGame with _$AflamGame {
  const factory AflamGame({
    @Default(0) int firstTeam,
    @Default(aflamDefaultTarget) int targetScore,

    /// Side 0, then side 1.
    @Default(<int>[0, 0]) List<int> scores,

    /// The turn on stage; -1 before the first one.
    @Default(-1) int turnIdx,

    /// The side on stage, its actor, and the side that names the title.
    int? team,
    String? actorUserId,
    int? pickingTeam,

    /// AFLAM_ACT: how long the actor reads the title before the stage time starts.
    int? prepMs,
    AflamHint? hint,
    AflamSecret? secret,
    @Default(<AflamTitle>[]) List<AflamTitle> suggestions,
    @Default(0) int reshufflesLeft,
    AflamResult? result,

    /// This turn's wrong guesses, oldest first.
    @Default(<AflamGuess>[]) List<AflamGuess> guesses,
    int? winnerTeam,
    @Default(<AflamTurnRecord>[]) List<AflamTurnRecord> turns,

    /// The game was paused and is starting again: the interrupted turn is replayed.
    @Default(false) bool resumed,
  }) = _AflamGame;

  const AflamGame._();

  /// `match:started.aflam`.
  factory AflamGame.started(Map<String, dynamic>? block) => AflamGame(
    firstTeam: _int(block?['firstTeam']) ?? 0,
    targetScore: _int(block?['targetScore']) ?? aflamDefaultTarget,
    scores: _scores(block?['scores'], const [0, 0]),
  );

  /// The `aflam` block of a snapshot (`room:join`, `match:resync`).
  factory AflamGame.fromSnapshot(Map<String, dynamic> block) {
    final turn = _map(block['turn']);
    final turnIdx = _int(turn?['turnIdx']) ?? -1;
    final secret = _map(block['secret']);
    final suggestions = _map(block['suggestions']);
    final result = _map(block['result']);
    final hint = _map(block['hint']);
    return AflamGame(
      firstTeam: _int(block['firstTeam']) ?? 0,
      targetScore: _int(block['targetScore']) ?? aflamDefaultTarget,
      scores: _scores(block['scores'], const [0, 0]),
      winnerTeam: _int(block['winnerTeam']),
      turnIdx: turnIdx,
      team: _int(turn?['team']),
      actorUserId: turn?['actorUserId'] as String?,
      pickingTeam: _int(turn?['pickingTeam']),
      prepMs: _int(block['prepMs']),
      hint: hint == null ? null : AflamHint.fromJson(hint),
      secret: secret == null ? null : AflamSecret.fromJson({...secret, 'turnIdx': turnIdx}),
      suggestions: _titles(suggestions?['titles']),
      reshufflesLeft: _int(suggestions?['reshufflesLeft']) ?? 0,
      result: result == null ? null : AflamResult.fromJson(result),
      turns: _turns(block['turns']),
    );
  }

  /// Wrong guesses kept on screen for one turn.
  static const int guessLimit = 30;

  int scoreOf(int team) => team >= 0 && team < scores.length ? scores[team] : 0;

  /// The part of the player [me] on side [myTeam] in the turn on stage.
  AflamPart partOf({required String? me, required int? myTeam}) {
    if (turnIdx < 0 || myTeam == null) return AflamPart.watcher;
    if (me != null && me == actorUserId) return AflamPart.actor;
    if (myTeam == team) return AflamPart.guesser;
    if (myTeam == pickingTeam) return AflamPart.picker;
    return AflamPart.watcher;
  }

  /// A `match:phase` of the game, with its `aflam` block. A phase without one
  /// (the first STARTING, PODIUM) changes nothing here.
  AflamGame onPhase(String phase, Map<String, dynamic>? block) {
    if (block == null) return this;
    final next = copyWith(
      scores: _scores(block['scores'], scores),
      targetScore: _int(block['targetScore']) ?? targetScore,
    );
    if (block['resumed'] == true) {
      return next.copyWith(
        resumed: true,
        prepMs: null,
        hint: null,
        secret: null,
        result: null,
        suggestions: const [],
        guesses: const [],
      );
    }
    final idx = _int(block['turnIdx']) ?? turnIdx;
    final turn = next.copyWith(
      turnIdx: idx,
      team: _int(block['team']) ?? next.team,
      actorUserId: block['actorUserId'] as String? ?? next.actorUserId,
      pickingTeam: _int(block['pickingTeam']) ?? next.pickingTeam,
      resumed: false,
    );
    final hint = _map(block['hint']);
    return switch (phase) {
      // A pick round starts clean: the titles on offer follow in their own event.
      'AFLAM_PICK' => turn.copyWith(
        prepMs: null,
        hint: null,
        secret: null,
        result: null,
        suggestions: const [],
        reshufflesLeft: 0,
        guesses: const [],
      ),
      'AFLAM_ACT' => turn.copyWith(
        prepMs: _int(block['prepMs']),
        hint: hint == null ? null : AflamHint.fromJson(hint),
        secret: secret?.turnIdx == idx ? secret : null,
        result: null,
        suggestions: const [],
      ),
      'AFLAM_RESULT' => turn.copyWith(result: AflamResult.fromJson(block), suggestions: const []),
      _ => turn,
    };
  }

  /// `match:aflam_suggestions`, and the ack of `match:aflam_suggest`.
  AflamGame onSuggestions(Map<String, dynamic> d) {
    if (!_thisTurn(d)) return this;
    return copyWith(
      suggestions: _titles(d['titles']),
      reshufflesLeft: _int(d['reshufflesLeft']) ?? reshufflesLeft,
    );
  }

  /// `match:aflam_secret`.
  AflamGame onSecret(Map<String, dynamic> d) {
    if (!_thisTurn(d) || d['title'] is! String) return this;
    return copyWith(secret: AflamSecret.fromJson({...d, 'turnIdx': _int(d['turnIdx']) ?? turnIdx}));
  }

  /// `match:aflam_guessed`.
  AflamGame onGuessed(Map<String, dynamic> d) {
    final userId = d['userId'];
    final text = d['text'];
    if (!_thisTurn(d) || userId is! String || text is! String) return this;
    final all = [...guesses, AflamGuess(userId: userId, text: text)];
    return copyWith(guesses: all.length > guessLimit ? all.sublist(all.length - guessLimit) : all);
  }

  /// `match:podium.aflam`.
  AflamGame onPodium(Map<String, dynamic>? block) {
    if (block == null) return this;
    return copyWith(
      winnerTeam: _int(block['winnerTeam']),
      scores: _scores(block['scores'], scores),
      turns: _turns(block['turns']),
    );
  }

  bool _thisTurn(Map<String, dynamic> d) {
    final t = _int(d['turnIdx']);
    return t == null || turnIdx < 0 || t == turnIdx;
  }
}

int? _int(Object? raw) => raw is num ? raw.toInt() : null;

Map<String, dynamic>? _map(Object? raw) => switch (raw) {
  final Map<String, dynamic> m => m,
  final Map<dynamic, dynamic> m => Map<String, dynamic>.from(m),
  _ => null,
};

List<int> _scores(Object? raw, List<int> fallback) =>
    raw is List && raw.length == 2 ? [for (final v in raw) _int(v) ?? 0] : fallback;

List<AflamTitle> _titles(Object? raw) => [
  if (raw is List)
    for (final t in raw)
      if (_map(t) case final Map<String, dynamic> m when m['id'] is String && m['title'] is String)
        AflamTitle.fromJson(m),
];

List<AflamTurnRecord> _turns(Object? raw) => [
  if (raw is List)
    for (final t in raw)
      if (_map(t) case final Map<String, dynamic> m) AflamTurnRecord.fromJson(m),
];
