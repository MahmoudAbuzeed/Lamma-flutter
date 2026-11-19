import '../../core/theme/theme.dart';
import '../../features/quiz/domain/quiz_card.dart';
import '../../features/quiz/domain/quiz_enums.dart';

/// The pane colour of a category, by its slug. Categories added on the server later get a
/// stable colour from their slug.
PaneHue categoryHue(String slug) => switch (slug) {
  'sports' => PaneHue.emerald,
  'geography' => PaneHue.sapphire,
  'music' => PaneHue.rose,
  'movies' => PaneHue.ruby,
  'television' => PaneHue.indigo,
  'history' => PaneHue.ember,
  'literature' => PaneHue.amethyst,
  'language' => PaneHue.teal,
  'science' => PaneHue.indigo,
  'gaming' => PaneHue.amethyst,
  'entertainment' => PaneHue.amber,
  'religion' => PaneHue.night,
  'food' => PaneHue.ember,
  'holidays' => PaneHue.night,
  'just-for-fun' => PaneHue.amber,
  'miscellaneous' => PaneHue.slate,
  _ => LammaPanes.pick(slug),
};

/// The pane colour of a quiz format, for quizzes that carry no category.
PaneHue formatHue(QuizFormat format) => switch (format) {
  QuizFormat.classic => PaneHue.amethyst,
  QuizFormat.multipleChoice => PaneHue.sapphire,
  QuizFormat.clickable => PaneHue.amber,
  QuizFormat.pictureClick => PaneHue.ruby,
  QuizFormat.map => PaneHue.emerald,
  QuizFormat.grid => PaneHue.indigo,
  QuizFormat.orderUp => PaneHue.ember,
  QuizFormat.sortable => PaneHue.teal,
  QuizFormat.slideshow => PaneHue.rose,
  QuizFormat.pictureBox => PaneHue.sapphire,
  QuizFormat.unknown => PaneHue.slate,
};

/// How a quiz looks before it has a cover of its own: its category's colour and picture,
/// or its format's when it has no category.
extension QuizCardStyle on QuizCard {
  PaneHue get hue {
    final slug = category?.slug;
    return slug == null ? formatHue(format) : categoryHue(slug);
  }

  String get art {
    final icon = category?.icon;
    return icon == null || icon.isEmpty ? format.emoji : icon;
  }

  /// The cover shows the category's picture, so the format needs its own mark.
  bool get showsFormatBadge => art != format.emoji && format != QuizFormat.unknown;

  /// Which of the three cover compositions this quiz uses; fixed per quiz.
  int get coverVariant {
    var hash = 0;
    for (final unit in id.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return hash % 3;
  }
}
