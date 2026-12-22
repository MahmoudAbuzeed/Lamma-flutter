import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import '../audio/haptics_service.dart';
import '../motion/motion.dart';
import 'level_mark.dart';

extension PlayDifficultyLabel on PlayDifficulty {
  PaneHue get hue => switch (this) {
    PlayDifficulty.easy => PaneHue.emerald,
    PlayDifficulty.medium => PaneHue.amber,
    PlayDifficulty.hard => PaneHue.ruby,
    PlayDifficulty.random => PaneHue.amethyst,
  };

  /// The level's colour on paper.
  Color color(LammaColors c) => level == null ? c.lilac : c.difficulty(level!.wire);

  String label(L10n l10n) => switch (this) {
    PlayDifficulty.easy => l10n.difficultyEasy,
    PlayDifficulty.medium => l10n.difficultyMedium,
    PlayDifficulty.hard => l10n.difficultyHard,
    PlayDifficulty.random => l10n.difficultyRandom,
  };
}

extension DifficultyLevelLabel on DifficultyLevel {
  PlayDifficulty get choice => PlayDifficulty.values[index];

  String label(L10n l10n) => choice.label(l10n);
}

/// Easy / medium / hard / random on one track: a pane of glass in the level's colour glides to
/// the chosen one, whose [LevelMark] plays. Tapping the chosen level only plays it again.
class DifficultyPicker extends ConsumerWidget {
  const DifficultyPicker({
    required this.value,
    required this.onChanged,
    super.key,
    this.enabled = true,
    this.showHeader = true,
  });

  final PlayDifficulty value;

  /// Not called for the level already chosen.
  final ValueChanged<PlayDifficulty> onChanged;
  final bool enabled;
  final bool showHeader;

  /// The gliding pane, for tests.
  static const Key thumbKey = Key('difficulty-thumb');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final motion = context.motion;
    final glide = motion.structure ? Motion.enter : Duration.zero;
    final pane = context.pane(value.hue);
    const levels = PlayDifficulty.values;
    final radius = LammaRadius.lg + context.feel.radiusBoost;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader) ...[
          Text(l10n.difficultyLevel, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
          const SizedBox(height: 6),
        ],
        Opacity(
          opacity: enabled ? 1 : 0.5,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: c.surface,
              shape: LammaShape.squircle(radius, side: BorderSide(color: c.outline)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(LammaSpace.xs),
                    child: AnimatedAlign(
                      alignment: AlignmentDirectional(2 * value.index / (levels.length - 1) - 1, 0),
                      duration: glide,
                      curve: Motion.emphasized,
                      child: FractionallySizedBox(
                        widthFactor: 1 / levels.length,
                        heightFactor: 1,
                        child: AnimatedContainer(
                          key: thumbKey,
                          duration: glide,
                          curve: Motion.emphasized,
                          decoration: ShapeDecoration(
                            gradient: pane.gradient,
                            shape: LammaShape.squircle(LammaRadius.inner(radius, LammaSpace.xs)),
                            shadows: [
                              if (motion.decor)
                                BoxShadow(
                                  color: pane.bottom.withValues(alpha: pane.bottom.a * 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
                  child: Row(
                    children: [
                      for (final d in levels)
                        Expanded(
                          child: _Level(
                            level: d,
                            selected: d == value,
                            glide: glide,
                            onTap: !enabled
                                ? null
                                : () {
                                    ref.read(hapticsProvider).tap();
                                    if (d != value) onChanged(d);
                                  },
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: glide,
          curve: Motion.emphasized,
          alignment: AlignmentDirectional.topStart,
          child: value == PlayDifficulty.random
              ? Padding(
                  padding: const EdgeInsets.only(top: LammaSpace.xs),
                  child: Text(
                    l10n.difficultyRandomHint,
                    style: LammaType.labelMd.copyWith(color: c.textMuted),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}

class _Level extends StatefulWidget {
  const _Level({
    required this.level,
    required this.selected,
    required this.glide,
    required this.onTap,
  });

  final PlayDifficulty level;
  final bool selected;
  final Duration glide;
  final VoidCallback? onTap;

  @override
  State<_Level> createState() => _LevelState();
}

class _LevelState extends State<_Level> with SingleTickerProviderStateMixin {
  late final _play = AnimationController(vsync: this, duration: Motion.slow, value: 1);

  @override
  void didUpdateWidget(_Level old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _replay();
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  void _replay() {
    if (context.motion.decor) _play.forward(from: 0);
  }

  void _tap() {
    if (widget.selected) _replay();
    widget.onTap!();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final level = widget.level;
    final selected = widget.selected;
    final onTap = widget.onTap == null ? null : _tap;
    final label = level.label(context.l10n);
    final on = context.pane(level.hue).on;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Squishy(
        onTap: onTap,
        enabled: onTap != null,
        pressedScale: 0.92,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 10),
          // The ink follows the pane, so a label is never light on light mid-glide.
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: selected ? on : c.textSecondary),
            duration: widget.glide,
            curve: Motion.emphasized,
            builder: (context, ink, _) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LevelMark(level, color: selected ? ink! : level.color(c), progress: _play),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: LammaType.labelMd.copyWith(
                      color: ink,
                      fontWeight: FontWeight.w600,
                      fontVariations: const [FontVariation('wght', 600)],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A small chip naming a level (or the random die while none is drawn yet).
class DifficultyBadge extends StatelessWidget {
  const DifficultyBadge({super.key, this.level, this.choice});

  final DifficultyLevel? level;

  /// Shown when no level is resolved yet (a lobby set to random).
  final PlayDifficulty? choice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final d = level?.choice ?? choice ?? PlayDifficulty.medium;
    final color = d.color(c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: color.a * 0.18),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: color.a * 0.6)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LevelMark(d, color: color, size: LammaIconSize.xs),
          const SizedBox(width: LammaSpace.xs),
          Text(d.label(l10n), style: LammaType.labelMd.copyWith(color: c.textPrimary), maxLines: 1),
        ],
      ),
    );
  }
}
