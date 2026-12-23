import 'package:intl/intl.dart' show NumberFormat;
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../domain/mode.dart';
import '../domain/quiz_card.dart';
import '../domain/quiz_enums.dart';

extension QuizCardQuestions on QuizCard {
  /// How many questions one play asks: a topic's round, any other quiz's whole list.
  String questionsLabel(L10n l10n) => isBank ? l10n.bankRound(drawCount!) : l10n.items(itemCount);

  /// How many times it was played, solo or by a player in a room; "New" before the first.
  String playedLabel(L10n l10n) => plays == 0
      ? l10n.neverPlayed
      : l10n.playedTimes(plays, NumberFormat.compact(locale: 'en').format(plays));
}

extension QuizFormatLabel on QuizFormat {
  String label(L10n l10n) => switch (this) {
    QuizFormat.classic => l10n.formatClassic,
    QuizFormat.multipleChoice => l10n.formatMultipleChoice,
    QuizFormat.clickable => l10n.formatClickable,
    QuizFormat.pictureClick => l10n.formatPictureClick,
    QuizFormat.map => l10n.formatMap,
    QuizFormat.grid => l10n.formatGrid,
    QuizFormat.orderUp => l10n.formatOrderUp,
    QuizFormat.sortable => l10n.formatSortable,
    QuizFormat.slideshow => l10n.formatSlideshow,
    QuizFormat.pictureBox => l10n.formatPictureBox,
    QuizFormat.unknown => '',
  };

  /// Emoji plus name, for chips and pickers.
  String chip(L10n l10n) => '$emoji ${label(l10n)}';

  /// How a round of this format is played, for the quiz page's About tab.
  String? howTo(L10n l10n) => switch (this) {
    QuizFormat.classic => l10n.howToClassic,
    QuizFormat.multipleChoice => l10n.howToMultipleChoice,
    QuizFormat.clickable => l10n.howToClickable,
    QuizFormat.pictureClick => l10n.howToPictureClick,
    QuizFormat.map => l10n.howToMap,
    QuizFormat.grid => l10n.howToGrid,
    QuizFormat.orderUp => l10n.howToOrderUp,
    QuizFormat.sortable => l10n.howToSortable,
    QuizFormat.slideshow => l10n.howToSlideshow,
    QuizFormat.pictureBox => l10n.howToPictureBox,
    QuizFormat.unknown => null,
  };
}

extension DifficultyName on Difficulty {
  String label(L10n l10n) => switch (this) {
    Difficulty.easy => l10n.difficultyEasy,
    Difficulty.medium => l10n.difficultyMedium,
    Difficulty.hard => l10n.difficultyHard,
    Difficulty.expert => l10n.difficultyExpert,
  };
}

extension ModeRuleTagLine on Mode {
  /// [ruleTags] on one line. Each tag is isolated left-to-right (LRI … PDI) so "10s/❓" keeps
  /// its order inside Arabic text, while the tags themselves still flow with the locale.
  String get ruleTagLine => ruleTags().map((t) => '\u2066$t\u2069').join('  ');
}
