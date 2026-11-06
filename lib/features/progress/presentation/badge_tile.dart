import 'package:flutter/material.dart' hide Badge;

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../domain/progress.dart';

/// Emoji in a tier-colored ring, level pips, progress ring when locked.
class BadgeTile extends StatelessWidget {
  const BadgeTile({required this.badge, super.key, this.onTap});

  final Badge badge;
  final VoidCallback? onTap;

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
    return Squishy(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: ShapeDecoration(
          color: c.surface,
          shape: LammaShape.squircle(
            LammaRadius.md,
            side: BorderSide(color: unlocked ? tier.base.withValues(alpha: 0.6) : c.outline),
          ),
          shadows: unlocked
              ? [BoxShadow(color: tier.base.withValues(alpha: 0.25), blurRadius: 12)]
              : const [],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 46,
              height: 46,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (!unlocked)
                    CircularProgressIndicator(
                      value: badge.progress,
                      strokeWidth: 3,
                      color: c.saffron,
                      backgroundColor: c.outline,
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: SweepGradient(colors: [tier.hi, tier.base, tier.lo, tier.hi]),
                      ),
                    ),
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(color: c.surfaceRaised, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: Opacity(
                      opacity: unlocked ? 1 : 0.45,
                      child: Text(badge.icon, style: const TextStyle(fontSize: 20)),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              badge.nameFor(arabic: Localizations.localeOf(context).languageCode == 'ar'),
              style: LammaType.labelSm.copyWith(color: unlocked ? c.textPrimary : c.textMuted),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 3),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= badge.maxLevel; i++)
                  Container(
                    width: 5,
                    height: 5,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i <= badge.level ? tier.base : c.outlineStrong,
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
