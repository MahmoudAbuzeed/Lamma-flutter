import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';
import 'glow_card.dart';
import 'lamma_emoji.dart';

/// One number with its label. Shows a chevron when it leads somewhere.
class StatTile extends StatelessWidget {
  const StatTile({
    required this.emoji,
    required this.label,
    required this.value,
    super.key,
    this.color,
    this.onTap,
  });

  final String emoji;
  final String label;
  final int value;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlowCard(
      onTap: onTap,
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LammaEmoji(emoji, size: LammaIconSize.xl),
              const Spacer(),
              if (onTap != null)
                Icon(LammaIcons.chevronEnd, size: LammaIconSize.xs, color: c.textMuted),
            ],
          ),
          const SizedBox(height: LammaSpace.xs),
          // Large totals (XP) shrink to fit a third-width tile instead of overflowing it.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: CountUp(
              value: value,
              style: LammaType.displaySm.copyWith(color: color ?? c.textPrimary),
              duration: Motion.slow,
            ),
          ),
          Text(
            label,
            style: LammaType.labelSm.copyWith(color: c.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
