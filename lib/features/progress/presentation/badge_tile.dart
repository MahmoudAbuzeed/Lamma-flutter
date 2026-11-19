import 'package:flutter/material.dart' hide Badge;

import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/progress.dart';

/// Round frame for badge and league art: a ring in the tier's metal around a disc tinted
/// with it. Without a [ring] it is the unearned state: a flat disc and faded art.
class Medallion extends StatelessWidget {
  const Medallion({required this.emoji, super.key, this.size = 56, this.ring, this.tint});

  final String emoji;
  final double size;

  /// Colours swept around the rim; the first and last should match so the seam is hidden.
  final List<Color>? ring;
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rim = ring;
    final earned = rim != null;
    final stroke = (size * 0.06).clamp(2.5, 5.0);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(earned ? stroke : 0),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: earned ? SweepGradient(colors: rim) : null,
      ),
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: tint == null
              ? c.surfaceGlass
              : Color.alphaBlend(tint!.withValues(alpha: 0.16), c.surface),
          shape: CircleBorder(side: earned ? BorderSide.none : BorderSide(color: c.hairline)),
        ),
        child: Center(
          child: Opacity(
            opacity: earned ? 1 : 0.45,
            child: LammaEmoji(emoji, size: size * 0.58),
          ),
        ),
      ),
    );
  }
}

/// A badge on a paper tile: its art in a medallion, then level pips once it is earned or
/// the progress toward it before that.
class BadgeTile extends StatelessWidget {
  const BadgeTile({required this.badge, super.key, this.onTap});

  final Badge badge;
  final VoidCallback? onTap;

  static const double _pad = LammaSpace.sm;
  static const double _art = 56;
  static const double _gap = LammaSpace.sm - 2;
  static const double _footer = 6;

  /// Height of a tile with a one-line name at the current text scale.
  static double height(BuildContext context) {
    final name =
        MediaQuery.textScalerOf(context).scale(LammaType.labelSm.fontSize!) *
        LammaType.labelSm.height!;
    return 2 * _pad + 2 + _art + _gap + name + LammaSpace.xs + _footer;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tier = switch (badge.level) {
      >= 4 => LammaColors.tiers[LeagueTier.gold]!,
      3 => LammaColors.tiers[LeagueTier.platinum]!,
      2 => LammaColors.tiers[LeagueTier.silver]!,
      _ => LammaColors.tiers[LeagueTier.bronze]!,
    };
    final unlocked = badge.unlocked;
    return GlowCard(
      onTap: onTap,
      radius: LammaRadius.md,
      padding: const EdgeInsets.all(_pad),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Medallion(
            emoji: badge.icon,
            size: _art,
            ring: unlocked ? [tier.hi, tier.base, tier.lo, tier.hi] : null,
            tint: unlocked ? tier.base : null,
          ),
          const SizedBox(height: _gap),
          Text(
            badge.nameFor(arabic: Localizations.localeOf(context).languageCode == 'ar'),
            style: LammaType.labelSm.copyWith(color: unlocked ? c.textPrimary : c.textMuted),
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: LammaSpace.xs),
          SizedBox(
            height: _footer,
            child: unlocked
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 1; i <= badge.maxLevel; i++)
                          Container(
                            width: _footer,
                            height: _footer,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: i <= badge.level ? tier.base : c.outline,
                            ),
                          ),
                      ],
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm),
                    child: Center(child: LammaProgressBar(value: badge.progress, height: 4)),
                  ),
          ),
        ],
      ),
    );
  }
}
