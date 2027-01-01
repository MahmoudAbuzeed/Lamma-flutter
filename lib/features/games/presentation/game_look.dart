import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../domain/game.dart';

/// One line of how a game is played, with its picture.
typedef GameStep = ({String emoji, String text});

/// How each game presents itself: its name, its line, its picture and colour, and how it is
/// played in three steps.
extension GameLook on GameKey {
  String title(L10n l10n) => switch (this) {
    GameKey.whereIsIt => l10n.gameWhereIsIt,
    GameKey.hiddenPicture => l10n.gameHiddenPicture,
  };

  String line(L10n l10n) => switch (this) {
    GameKey.whereIsIt => l10n.gameWhereIsItLine,
    GameKey.hiddenPicture => l10n.gameHiddenPictureLine,
  };

  String get emoji => switch (this) {
    GameKey.whereIsIt => '🌍',
    GameKey.hiddenPicture => '🧩',
  };

  PaneHue get hue => switch (this) {
    GameKey.whereIsIt => PaneHue.sapphire,
    GameKey.hiddenPicture => PaneHue.amethyst,
  };

  /// Seconds for a question, as the game's own mode has them.
  int get seconds => switch (this) {
    GameKey.whereIsIt => 30,
    GameKey.hiddenPicture => 20,
  };

  /// [room] adds what is different when others play too.
  List<GameStep> steps(L10n l10n, {bool room = false}) => switch (this) {
    GameKey.whereIsIt => [
      (emoji: '🖼️', text: l10n.gameWhereIsItStep1),
      (emoji: '📍', text: l10n.gameWhereIsItStep2),
      if (room)
        (emoji: '👥', text: l10n.gameWhereIsItStepRoom)
      else
        (emoji: '🎯', text: l10n.gameWhereIsItStep3),
    ],
    GameKey.hiddenPicture => [
      (emoji: '🧩', text: l10n.gameHiddenPictureStep1),
      (emoji: '👆', text: l10n.gameHiddenPictureStep2),
      (emoji: '⚡', text: l10n.gameHiddenPictureStep3),
      if (room) (emoji: '👥', text: l10n.gameHiddenPictureStepRoom),
    ],
  };
}
