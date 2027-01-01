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
  }) = _GameEntry;

  const GameEntry._();

  factory GameEntry.fromJson(Map<String, dynamic> json) => _$GameEntryFromJson(json);

  GameKey? get game => GameKey.of(key);
}

@freezed
abstract class GameMode with _$GameMode {
  const factory GameMode({required String id, required String slug}) = _GameMode;

  factory GameMode.fromJson(Map<String, dynamic> json) => _$GameModeFromJson(json);
}
