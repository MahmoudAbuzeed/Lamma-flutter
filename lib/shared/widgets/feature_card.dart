import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glow_card.dart';

/// Entry card for a feature (Showdown, play together, packs): artwork, title,
/// one line of explanation and a chevron.
class FeatureCard extends StatelessWidget {
  const FeatureCard({
    required this.title,
    super.key,
    this.subtitle,
    this.emoji,
    this.icon,
    this.accent,
    this.onTap,
    this.hero = false,
  }) : assert(emoji != null || icon != null, 'Give the card an emoji or an icon');

  final String title;
  final String? subtitle;

  /// Content artwork (⚔️, 🎁). Use [icon] for plain chrome.
  final String? emoji;
  final IconData? icon;
  final Color? accent;
  final VoidCallback? onTap;

  /// The one card per screen that gets the hero glow.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = accent ?? c.saffron;
    return GlowCard(
      glow: hero ? GlowLevel.hero : GlowLevel.card,
      accent: tint,
      onTap: onTap,
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [tint.withValues(alpha: 0.22), c.surface],
      ),
      child: Row(
        children: [
          if (emoji != null)
            Text(emoji!, style: const TextStyle(fontSize: 36))
          else
            Container(
              width: 48,
              height: 48,
              decoration: ShapeDecoration(
                color: tint.withValues(alpha: 0.18),
                shape: LammaShape.squircle(LammaRadius.md),
              ),
              child: Icon(icon, color: tint, size: 26),
            ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                if (subtitle != null)
                  Text(subtitle!, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
          if (onTap != null) Icon(Icons.chevron_right_rounded, color: c.textMuted),
        ],
      ),
    );
  }
}
