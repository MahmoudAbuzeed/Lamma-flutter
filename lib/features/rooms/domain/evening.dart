import 'package:freezed_annotation/freezed_annotation.dart';

import '../../games/domain/game.dart';

part 'evening.freezed.dart';
part 'evening.g.dart';

/// What `nextModeId` and `room:start` say for «سهرة»: four short games in a row, no quiz.
const String eveningModeRef = 'evening';

/// Where a night stands.
enum EveningPhase {
  playing,

  /// The next game starts by itself at [Evening.nextAt].
  between,

  /// The next game waits for the host.
  waiting,
  done;

  static EveningPhase fromWire(String? wire) =>
      values.firstWhere((p) => p.name == wire, orElse: () => EveningPhase.done);
}

String _phaseToWire(EveningPhase p) => p.name;

/// What one player took from one game.
@freezed
abstract class EveningPlace with _$EveningPlace {
  const factory EveningPlace({
    required String userId,
    @Default(0) int score,
    @Default(0) int place,
    @Default(0) int points,
  }) = _EveningPlace;

  factory EveningPlace.fromJson(Map<String, dynamic> json) => _$EveningPlaceFromJson(json);
}

@freezed
abstract class EveningGame with _$EveningGame {
  const factory EveningGame({
    required String key,
    String? matchId,

    /// Null until the game is over; empty for one the host stopped.
    List<EveningPlace>? places,
  }) = _EveningGame;

  const EveningGame._();

  factory EveningGame.fromJson(Map<String, dynamic> json) => _$EveningGameFromJson(json);

  /// Null for a game this build does not know.
  GameKey? get game => GameKey.of(key);
  bool get isOver => places != null;
}

@freezed
abstract class EveningRow with _$EveningRow {
  const factory EveningRow({
    required String userId,
    @Default('') String name,
    String? avatarUrl,
    @Default(0) int points,
    @Default(0) int wins,
    @Default(1) int place,
  }) = _EveningRow;

  factory EveningRow.fromJson(Map<String, dynamic> json) => _$EveningRowFromJson(json);
}

/// `room:evening` and `RoomState.evening` (contracts 0.47.0): the night a room is playing. The
/// points and the places are the server's.
@freezed
abstract class Evening with _$Evening {
  const factory Evening({
    required String id,
    @JsonKey(name: 'state', fromJson: EveningPhase.fromWire, toJson: _phaseToWire)
    @Default(EveningPhase.playing)
    EveningPhase phase,

    /// The game being played or coming next; the number of games once the night is over.
    @Default(0) int idx,
    @Default(<EveningGame>[]) List<EveningGame> games,
    @Default(<EveningRow>[]) List<EveningRow> table,
    int? nextAt,

    /// Why the next game waits: `not_enough_players | start_failed`.
    String? waiting,
  }) = _Evening;

  const Evening._();

  factory Evening.fromJson(Map<String, dynamic> json) => _$EveningFromJson(json);

  bool get isOver => phase == EveningPhase.done;

  /// Between two games: the host may start the next one now.
  bool get awaitsNext => phase == EveningPhase.between || phase == EveningPhase.waiting;

  EveningGame? get next => idx < games.length ? games[idx] : null;

  /// The last game that was played to its end or stopped.
  EveningGame? get last => games.where((g) => g.isOver).lastOrNull;

  bool holds(String matchId) => games.any((g) => g.matchId == matchId);

  /// Whoever has the most, more than one of them when they are level; nobody with no points.
  List<EveningRow> get winners => [
    for (final r in table)
      if (r.place == 1 && r.points > 0) r,
  ];
}
