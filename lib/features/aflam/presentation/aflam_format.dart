import '../../../core/l10n/gen/l10n.dart';
import '../domain/aflam_models.dart';

String aflamKindLabel(L10n l10n, String? kind) => switch (kind) {
  'play' => l10n.aflamKindPlay,
  'series' => l10n.aflamKindSeries,
  _ => l10n.aflamKindFilm,
};

String? aflamOriginLabel(L10n l10n, String? origin) => switch (origin) {
  'arab' => l10n.aflamOriginArab,
  'foreign' => l10n.aflamOriginForeign,
  _ => null,
};

/// «فيلم · عربي»: what a title is, for a card.
String aflamKindLine(L10n l10n, String? kind, String? origin) =>
    [aflamKindLabel(l10n, kind), ?aflamOriginLabel(l10n, origin)].join(' · ');

/// «فيلم · عربي · 3 كلمات»: what the guessers may know.
String aflamHintLine(L10n l10n, AflamHint hint) => [
  aflamKindLabel(l10n, hint.kind),
  ?aflamOriginLabel(l10n, hint.origin),
  if (hint.words > 0) l10n.aflamWords(hint.words),
].join(' · ');

/// The emoji of a kind of work (each has bundled art).
String aflamKindEmoji(String? kind) => switch (kind) {
  'play' => '🎭',
  'series' => '📺',
  _ => '🎬',
};

String aflamOutcomeLabel(L10n l10n, String? outcome) => switch (outcome) {
  'guessed' => l10n.aflamOutcomeGuessed,
  'passed' => l10n.aflamOutcomePassed,
  'forfeit' => l10n.aflamOutcomeForfeit,
  _ => l10n.aflamOutcomeTimeout,
};

String aflamAwardLabel(L10n l10n, String key) => switch (key) {
  'best_actor' => l10n.aflamAwardBestActor,
  'quick_scene' => l10n.aflamAwardQuickScene,
  'sharp_eye' => l10n.aflamAwardSharpEye,
  _ => key.replaceAll('_', ' '),
};

String aflamAwardEmoji(String key) => switch (key) {
  'best_actor' => '🎭',
  'quick_scene' => '⚡',
  'sharp_eye' => '🎯',
  _ => '🏅',
};
