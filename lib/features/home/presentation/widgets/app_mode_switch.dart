import 'package:flutter/material.dart';

import '../../../../core/app_mode/app_mode.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';

/// Home's switch between playing alone and playing with people: a pill with a thumb that
/// glides to the chosen side. Each side can call from the other one: Party wears the count of
/// fresh invitations, Solo a dot while today's play is still owed.
class AppModeSwitch extends StatelessWidget {
  const AppModeSwitch({
    required this.value,
    required this.onChanged,
    super.key,
    this.invites = 0,
    this.streakAtRisk = false,
  });

  final AppMode value;

  /// Not called for the side already chosen.
  final ValueChanged<AppMode> onChanged;
  final int invites;
  final bool streakAtRisk;

  static const Key soloKey = Key('app-mode-solo');
  static const Key partyKey = Key('app-mode-party');

  /// The gliding thumb, for tests.
  static const Key thumbKey = Key('app-mode-thumb');

  static const double height = 48;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final motion = context.motion;
    final party = value == AppMode.party;
    final glide = motion.structure ? Motion.base : Duration.zero;
    final showInvites = invites > 0 && !party;
    final showAtRisk = streakAtRisk && party;
    return SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.outline)),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(LammaSpace.xs),
                child: AnimatedAlign(
                  alignment: party
                      ? AlignmentDirectional.centerEnd
                      : AlignmentDirectional.centerStart,
                  duration: glide,
                  curve: Motion.emphasized,
                  child: FractionallySizedBox(
                    widthFactor: 0.5,
                    heightFactor: 1,
                    child: DecoratedBox(
                      key: thumbKey,
                      decoration: ShapeDecoration(
                        color: c.saffron,
                        shape: LammaShape.chip,
                        shadows: motion.decor
                            ? [
                                BoxShadow(
                                  color: c.saffron.withValues(alpha: c.saffron.a * 0.3),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ]
                            : const [],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // The segments span the whole pill, so each is a 48 pt target.
            Row(
              children: [
                Expanded(
                  child: _Segment(
                    key: soloKey,
                    label: l10n.appModeSolo,
                    semanticLabel: showAtRisk
                        ? '${l10n.appModeSolo}, ${l10n.streakAtRisk}'
                        : l10n.appModeSolo,
                    icon: LammaIcons.user,
                    selected: !party,
                    glide: glide,
                    onTap: party ? () => onChanged(AppMode.solo) : null,
                    trailing: showAtRisk
                        ? DecoratedBox(
                            decoration: ShapeDecoration(
                              color: c.timerWarn,
                              shape: const CircleBorder(),
                            ),
                            child: const SizedBox.square(dimension: LammaSpace.sm),
                          )
                        : null,
                  ),
                ),
                Expanded(
                  child: _Segment(
                    key: partyKey,
                    label: l10n.appModeParty,
                    semanticLabel: showInvites
                        ? '${l10n.appModeParty}, ${l10n.appModePartyInvites(invites)}'
                        : l10n.appModeParty,
                    icon: LammaIcons.together,
                    selected: party,
                    glide: glide,
                    onTap: party ? null : () => onChanged(AppMode.party),
                    trailing: showInvites ? CountBadge(count: invites) : null,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.semanticLabel,
    required this.icon,
    required this.selected,
    required this.glide,
    required this.onTap,
    super.key,
    this.trailing,
  });

  final String label;
  final String semanticLabel;
  final IconData icon;
  final bool selected;
  final Duration glide;

  /// Null on the chosen side: tapping it again does nothing.
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: semanticLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
            // The ink follows the thumb, so a label is never light on light mid-glide.
            child: TweenAnimationBuilder<Color?>(
              tween: ColorTween(end: selected ? c.onSaffron : c.textSecondary),
              duration: glide,
              curve: Motion.emphasized,
              builder: (context, ink, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: LammaIconSize.md, color: ink),
                  const SizedBox(width: LammaSpace.sm),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LammaType.labelLg.copyWith(
                        color: ink,
                        fontWeight: FontWeight.w600,
                        fontVariations: const [FontVariation('wght', 600)],
                      ),
                    ),
                  ),
                  if (trailing != null) ...[const SizedBox(width: LammaSpace.sm), trailing!],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
