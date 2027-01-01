import 'package:freezed_annotation/freezed_annotation.dart';

import '../../../core/flags/feature_flags.dart';

part 'game.freezed.dart';
part 'game.g.dart';

/// The games this build can play. `GET /games` may list more; those are skipped.
enum GameKey {
  /// «فين ده؟»: a photo of a place, and a globe to put a pin on.
  whereIsIt('where-is-it', FlagKeys.gameWhereIsIt),

  /// «الصورة المستخبية»: a covered photo whose tiles lift while the clock runs.
  hiddenPicture('hidden-picture', FlagKeys.gameHiddenPicture);

  const GameKey(this.wire, this.flag);

  /// The key on the shelf, and the slug of the game's mode.
  final String wire;

  /// Each game has a switch of its own, off unless the server says on.
  final String flag;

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
/// neither is on any list: both are read by name.
@freezed
abstract class GameEntry with _$GameEntry {
  const factory GameEntry({
    required String key,
    required GameMode mode,
    required String quizId,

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
