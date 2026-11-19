import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glass_pane.dart';
import 'glow_card.dart';
import 'lamma_emoji.dart';

/// Entry card for a feature (Showdown, play together, packs): artwork, title, one line of
/// explanation and a chevron. On paper by default; [hero] makes it the screen's lit pane.
class FeatureCard extends StatelessWidget {
  const FeatureCard({
    required this.title,
    super.key,
    this.subtitle,
    this.emoji,
    this.icon,
    this.hue = PaneHue.teal,
    this.onTap,
    this.hero = false,
  }) : assert(emoji != null || icon != null, 'Give the card an emoji or an icon');

  final String title;
  final String? subtitle;

  /// Content artwork (⚔️, 🎁). Use [icon] for plain chrome.
  final String? emoji;
  final IconData? icon;
  final PaneHue hue;
  final VoidCallback? onTap;

  /// The one card per screen drawn as glass.
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = LammaPanes.of(hue);
    final texts = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: LammaType.displaySm.copyWith(color: hero ? pane.on : c.textPrimary),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              style: LammaType.labelLg.copyWith(color: hero ? pane.onMuted : c.textSecondary),
            ),
        ],
      ),
    );
    if (hero) {
      return GlassPane(
        hue: hue,
        hero: true,
        onTap: onTap,
        glowAt: AlignmentDirectional.centerStart,
        child: Row(
          children: [
            if (emoji != null)
              LammaEmoji(emoji!, size: 52)
            else
              Icon(icon, size: 36, color: pane.on),
            const SizedBox(width: LammaSpace.md),
            texts,
            if (onTap != null)
              Icon(LammaIcons.chevronEnd, size: LammaIconSize.md, color: pane.onMuted),
          ],
        ),
      );
    }
    final tile = Color.alphaBlend(pane.top.withValues(alpha: 0.12), c.surface);
    return GlowCard(
      onTap: onTap,
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: tile,
              shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
            ),
            child: emoji != null
                ? LammaEmoji(emoji!, size: 34)
                : Icon(
                    icon,
                    size: LammaIconSize.xl,
                    color: Theme.of(context).brightness == Brightness.dark ? pane.glow : pane.top,
                  ),
          ),
          const SizedBox(width: LammaSpace.md),
          texts,
          if (onTap != null)
            Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
        ],
      ),
    );
  }
}
