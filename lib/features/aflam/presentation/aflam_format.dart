import 'package:flutter/widgets.dart';

import '../../../core/l10n/gen/l10n.dart';
import '../../../core/theme/theme.dart';
import '../domain/aflam_models.dart';

/// The pane a side is drawn in: side 0 is red and side 1 is blue, as the
/// server's `teamInfo[].color` says.
PaneHue aflamTeamHue(int team) => team == 0 ? PaneHue.ruby : PaneHue.sapphire;

/// A side's colour for a border, a dot or a score.
Color aflamTeamColor(BuildContext context, int team) => context.pane(aflamTeamHue(team)).top;

/// The name its players gave a side, or the app's own for its colour.
String aflamTeamName(L10n l10n, int team, {String? custom}) =>
    custom != null && custom.trim().isNotEmpty
    ? custom.trim()
    : (team == 0 ? l10n.teamRed : l10n.teamBlue);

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
