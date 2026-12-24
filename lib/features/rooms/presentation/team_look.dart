import 'package:flutter/material.dart';

import '../../../core/l10n/gen/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';

/// The pane a side is drawn in: side 0 is red and side 1 is blue, as the
/// server's `teamInfo[].color` says.
PaneHue teamHue(int team) => team == 0 ? PaneHue.ruby : PaneHue.sapphire;

/// A side's colour for a border, a dot or a score.
Color teamColor(BuildContext context, int team) => context.pane(teamHue(team)).top;

/// The name its players gave a side, or the app's own for its colour.
String teamLabel(L10n l10n, int team, {String? custom}) =>
    custom != null && custom.trim().isNotEmpty
    ? custom.trim()
    : (team == 0 ? l10n.teamRed : l10n.teamBlue);

/// [teamLabel] where there is room for one word: the colour alone.
String teamShortLabel(L10n l10n, int team, {String? custom}) =>
    custom != null && custom.trim().isNotEmpty
    ? custom.trim()
    : (team == 0 ? l10n.teamRedShort : l10n.teamBlueShort);

/// A side's name and score in the header of a game of two teams.
class TeamScorePill extends StatelessWidget {
  const TeamScorePill({
    required this.team,
    required this.name,
    required this.score,
    super.key,
    this.shortName,
    this.lit = false,
    this.mine = false,
    this.mark,
  });

  final int team;
  final String name;
  final int score;

  /// What is drawn in place of [name], which is still read out.
  final String? shortName;

  /// Filled with the side's colour: it is this side's moment.
  final bool lit;

  /// The viewer's own side, with a heavier edge.
  final bool mine;

  /// A small sign after the score (the side has locked its answer).
  final ({IconData icon, String label})? mark;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(teamHue(team));
    final ink = lit ? pane.on : c.textPrimary;
    final sign = mark;
    return Semantics(
      label: '$name: $score${sign == null ? '' : ', ${sign.label}'}',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: context.motion.structure ? Motion.fast : Duration.zero,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.xs),
        decoration: ShapeDecoration(
          color: lit ? pane.top : c.surface,
          shape: StadiumBorder(
            side: BorderSide(color: pane.top, width: mine ? 2.5 : 1),
          ),
        ),
        // A long score with large text shrinks; the name gives way before it does.
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            children: [
              Expanded(
                child: Text(
                  shortName ?? name,
                  style: LammaType.labelMd.copyWith(color: ink),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: LammaSpace.xs),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.7),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CountUp(
                        value: score,
                        style: LammaType.statMd.copyWith(color: ink),
                        duration: Motion.slow,
                      ),
                      if (sign != null) ...[
                        const SizedBox(width: LammaSpace.xs),
                        Icon(sign.icon, size: LammaIconSize.sm, color: ink),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
