import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/mascot.dart';
import '../domain/mode.dart';
import 'format_label.dart';

/// How a mode presents itself everywhere: a colour, an emblem, Nour's costume and one line
/// that sells it.
class ModeStyle {
  const ModeStyle({
    required this.accent,
    required this.emblem,
    required this.costume,
    required this.hook,
  });

  final Color accent;
  final String emblem;
  final MascotCostume costume;
  final String hook;
}

extension ModeCostume on Mode {
  /// Official slugs map directly; user-made modes dress by their defining rule.
  MascotCostume get costume {
    final known = MascotCostume.forSlug(slug);
    if (known != MascotCostume.none) return known;
    final r = parsed;
    if (r.bingo.enabled) return MascotCostume.bingo;
    if (r.wager.enabled) return MascotCostume.wager;
    if (r.suddenDeath) return MascotCostume.suddenDeath;
    if (r.minefield.enabled) return MascotCostume.minefield;
    if (_isFast(r)) return MascotCostume.speed;
    return MascotCostume.none;
  }
}

bool _isFast(ModeRules r) => r.timer.kind == TimerKind.perItem && r.timer.seconds <= 10;

ModeStyle modeStyleOf(BuildContext context, Mode mode) {
  final c = context.colors;
  final l10n = context.l10n;
  final r = mode.parsed;
  final (Color accent, String? hook) = switch (mode.slug) {
    'classic' => (c.saffron, l10n.modeHookClassic),
    'minefield' => (c.coral, l10n.modeHookMinefield(r.minefield.lives)),
    'forced-order' => (c.saffronDeep, l10n.modeHookForcedOrder),
    'random-order' => (c.lagoon, l10n.modeHookRandomOrder),
    'sudden-death' => (c.wrong, l10n.modeHookSuddenDeath),
    'speed-run' => (c.flameMid, l10n.modeHookSpeedRun(r.timer.seconds)),
    'wager-party' => (c.coin, l10n.modeHookWagerParty),
    'buzzer' => (c.flameStart, l10n.modeHookBuzzer),
    'live-5' => (c.correct, l10n.modeHookLive5),
    'showdown' => (c.flameEnd, l10n.modeHookShowdown),
    'trivia-bingo' => (c.lilac, l10n.modeHookTriviaBingo),
    _ => (_derivedAccent(c, r), null),
  };
  final description = mode.description;
  return ModeStyle(
    accent: accent,
    emblem: mode.emoji,
    costume: mode.costume,
    hook: hook ?? (description != null && description.isNotEmpty ? description : mode.ruleTagLine),
  );
}

/// Same precedence as [Mode.emoji], so a user-made mode's colour matches its emblem.
Color _derivedAccent(LammaColors c, ModeRules r) {
  if (r.bingo.enabled) return c.lilac;
  if (r.buzzer.enabled) return c.flameStart;
  if (r.wager.enabled) return c.coin;
  if (r.team.enabled) return c.lagoon;
  if (r.suddenDeath) return c.wrong;
  if (r.minefield.enabled) return c.coral;
  if (_isFast(r)) return c.flameMid;
  return c.saffron;
}

/// One rule tag ("⏱️ 10s/❓") as a small pill: outlined on paper, frosted on a glass pane.
class RuleChip extends StatelessWidget {
  const RuleChip(this.text, {super.key, this.pane});

  final String text;

  /// The pane the chip sits on; null on paper.
  final PanePalette? pane;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = this.pane;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: ShapeDecoration(
        color: pane?.onFaint ?? c.surfaceRaised,
        shape: StadiumBorder(side: pane == null ? BorderSide(color: c.hairline) : BorderSide.none),
      ),
      // Left to right so "10s/❓" keeps its order inside Arabic text.
      child: EmojiText(
        text,
        textDirection: TextDirection.ltr,
        style: LammaType.labelSm.copyWith(color: pane?.on ?? c.textSecondary),
      ),
    );
  }
}
