import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../boards/domain/board_models.dart';
import '../domain/game.dart';

/// One line of how a game is played, with its picture.
typedef GameStep = ({String emoji, String text});

/// How each game presents itself: its name, its line, its picture and colour, and how it is
/// played in three steps.
extension GameLook on GameKey {
  String title(L10n l10n) => switch (this) {
    GameKey.whereIsIt => l10n.gameWhereIsIt,
    GameKey.hiddenPicture => l10n.gameHiddenPicture,
    GameKey.quickEye => l10n.gameQuickEye,
    GameKey.spotTheDifference => l10n.gameSpotDifference,
    GameKey.memoryPairs => l10n.gameMemoryPairs,
    GameKey.drawAndGuess => l10n.gameDrawGuess,
  };

  String line(L10n l10n) => switch (this) {
    GameKey.whereIsIt => l10n.gameWhereIsItLine,
    GameKey.hiddenPicture => l10n.gameHiddenPictureLine,
    GameKey.quickEye => l10n.gameQuickEyeLine,
    GameKey.spotTheDifference => l10n.gameSpotDifferenceLine,
    GameKey.memoryPairs => l10n.gameMemoryPairsLine,
    GameKey.drawAndGuess => l10n.gameDrawGuessLine,
  };

  String get emoji => switch (this) {
    GameKey.whereIsIt => '🌍',
    GameKey.hiddenPicture => '🧩',
    GameKey.quickEye => '👀',
    GameKey.spotTheDifference => '🔍',
    GameKey.memoryPairs => '🧠',
    GameKey.drawAndGuess => '🎨',
  };

  PaneHue get hue => switch (this) {
    GameKey.whereIsIt => PaneHue.sapphire,
    GameKey.hiddenPicture => PaneHue.amethyst,
    GameKey.quickEye => PaneHue.rose,
    GameKey.spotTheDifference => PaneHue.ember,
    GameKey.memoryPairs => PaneHue.indigo,
    GameKey.drawAndGuess => PaneHue.emerald,
  };

  /// How long a game goes on: [roundSize] questions on the mode's own clock, or for a board
  /// game what it is played to, alone or in a room of [length].
  String lasts(
    L10n l10n, {
    required int roundSize,
    bool room = false,
    BoardLength length = BoardLength.normal,
  }) => switch (this) {
    GameKey.whereIsIt => l10n.gameRound(roundSize, 30),
    GameKey.hiddenPicture => l10n.gameRound(roundSize, 20),
    _ when room => length.says(l10n, this),
    GameKey.quickEye => l10n.boardSoloEye,
    GameKey.spotTheDifference => l10n.boardSoloDiff,
    GameKey.memoryPairs => l10n.boardSoloMemory,
    GameKey.drawAndGuess => l10n.boardSoloDraw,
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
    GameKey.quickEye => [
      (emoji: '👀', text: l10n.gameQuickEyeStep1),
      (emoji: '👆', text: l10n.gameQuickEyeStep2),
      if (room)
        (emoji: '⚡', text: l10n.gameQuickEyeStepRoom)
      else
        (emoji: '⏱', text: l10n.gameQuickEyeStep3),
      (emoji: '🧊', text: l10n.gameQuickEyeStep4),
    ],
    GameKey.spotTheDifference => [
      (emoji: '🔍', text: l10n.gameSpotDifferenceStep1),
      (emoji: '👆', text: l10n.gameSpotDifferenceStep2),
      if (room) (emoji: '👥', text: l10n.gameSpotDifferenceStepRoom),
      (emoji: '🧊', text: l10n.gameSpotDifferenceStep3),
    ],
    GameKey.memoryPairs => [
      (emoji: '🃏', text: l10n.gameMemoryPairsStep1),
      (emoji: '🧩', text: l10n.gameMemoryPairsStep2),
      if (room)
        (emoji: '👥', text: l10n.gameMemoryPairsStepRoom)
      else
        (emoji: '🧠', text: l10n.gameMemoryPairsStep3),
    ],
    GameKey.drawAndGuess when room => [
      (emoji: '✏️', text: l10n.gameDrawGuessStepRoom1),
      (emoji: '💬', text: l10n.gameDrawGuessStepRoom2),
      (emoji: '🎯', text: l10n.gameDrawGuessStepRoom3),
      (emoji: '🎨', text: l10n.gameDrawGuessStepRoom4),
    ],
    GameKey.drawAndGuess => [
      (emoji: '✏️', text: l10n.gameDrawGuessStep1),
      (emoji: '💬', text: l10n.gameDrawGuessStep2),
      (emoji: '⚡', text: l10n.gameDrawGuessStep3),
    ],
  };
}

/// What a length the host picks means for a board game.
extension BoardLengthLook on BoardLength {
  String label(L10n l10n) => switch (this) {
    BoardLength.short => l10n.boardShort,
    BoardLength.normal => l10n.boardNormal,
    BoardLength.long => l10n.boardLong,
  };

  String says(L10n l10n, GameKey game) => switch (game.board) {
    BoardKind.quickEye => l10n.boardRoomEye(targetOf(BoardKind.quickEye)),
    BoardKind.differences => l10n.boardRoomDiff(targetOf(BoardKind.differences)),
    BoardKind.memory => l10n.boardRoomMemory(targetOf(BoardKind.memory)),
    BoardKind.draw => l10n.boardRoomDraw(targetOf(BoardKind.draw)),
    null => '',
  };
}
