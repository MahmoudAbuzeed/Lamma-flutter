import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/flags/feature_flags.dart';
import '../../boards/domain/board_models.dart';

part 'game.freezed.dart';
part 'game.g.dart';

/// The games this build can play. `GET /games` may list more; those are skipped.
enum GameKey {
  /// «فين ده؟»: a photo of a place, and a globe to put a pin on.
  whereIsIt('where-is-it', FlagKeys.gameWhereIsIt),

  /// «الصورة المستخبية»: a covered photo whose tiles lift while the clock runs.
  hiddenPicture('hidden-picture', FlagKeys.gameHiddenPicture),

  /// «العين السريعة», «الفرق فين؟» and «كروت الذاكرة»: played on a board, with no quiz.
  quickEye('quick-eye', FlagKeys.gameQuickEye),
  spotTheDifference('spot-the-difference', FlagKeys.gameSpotDifference),
  memoryPairs('memory-pairs', FlagKeys.gameMemoryPairs),

  /// «ارسم وخمّن»: a player draws a word and the others guess it; alone, doodles to name.
  drawAndGuess('draw-and-guess', FlagKeys.gameDrawGuess);

  const GameKey(this.wire, this.flag);

  /// The key on the shelf, and the slug of the game's mode.
  final String wire;

  /// Each game has a switch of its own, off unless the server says on.
  final String flag;

  /// The board the game is played on; null for one that plays a pack of questions.
  BoardKind? get board => BoardKind.of(wire);

  static GameKey? of(String? wire) => values.where((g) => g.wire == wire).firstOrNull;

  /// The game a pack belongs to (`game:<key>` among its tags); null for any quiz.
  static GameKey? ofTags(Iterable<String> tags) {
    for (final t in tags) {
      if (t.startsWith('game:')) return of(t.substring('game:'.length));
    }
    return null;
  }
}

/// One game on the shelf (`GET /games`, contracts 0.43.0). It plays one pack in one mode, and
/// neither is on any list: both are read by name. A board game has a mode and no pack (0.45.0).
@freezed
abstract class GameEntry with _$GameEntry {
  const factory GameEntry({
    required String key,
    required GameMode mode,

    /// Null for a game with no quiz.
    String? quizId,

    /// Questions in a round.
    @Default(10) int roundSize,
    @Default(true) bool solo,
    @Default(true) bool room,

    /// The same game with other pictures or words (contracts 0.48.0); none while they are off.
    @Default(<GameSet>[]) List<GameSet> sets,
  }) = _GameEntry;

  const GameEntry._();

  factory GameEntry.fromJson(Map<String, dynamic> json) => _$GameEntryFromJson(json);

  GameKey? get game => GameKey.of(key);

  List<GameSet> setsFor({required bool inRoom}) => [
    for (final s in sets)
      if (inRoom ? s.room : s.solo) s,
  ];

  /// The set a room is playing, by the pack it picked or the set it asks for.
  GameSet? setOf({String? quizId, String? setKey}) =>
      sets.where((s) => s.quizId == null ? s.key == setKey : s.quizId == quizId).firstOrNull;
}

/// An extra set of a game. One with a [quizId] is a pack of its own; one without is asked for
/// by its [key].
@freezed
abstract class GameSet with _$GameSet {
  const factory GameSet({
    required String key,
    @Default('') String name,
    String? quizId,
    @Default(0) int itemCount,
    @Default(true) bool isPremium,
    @Default(true) bool solo,
    @Default(true) bool room,
  }) = _GameSet;

  const GameSet._();

  factory GameSet.fromJson(Map<String, dynamic> json) => _$GameSetFromJson(json);

  /// What a room's settings say to play this set of [game]; null is the game's own.
  static Map<String, dynamic> roomPatch(GameEntry game, GameSet? set) =>
      game.quizId == null ? {'nextGameSet': set?.key} : {'nextQuizId': set?.quizId ?? game.quizId};
}

@freezed
abstract class GameMode with _$GameMode {
  const factory GameMode({required String id, required String slug}) = _GameMode;

  factory GameMode.fromJson(Map<String, dynamic> json) => _$GameModeFromJson(json);
}
