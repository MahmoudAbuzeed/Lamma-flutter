import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glass_pane.dart';
import 'glow_card.dart';
import 'lamma_emoji.dart';

/// Entry card for a feature (Showdown, Aflam, packs): artwork, title, one line of
/// explanation and a chevron. On paper by default; [hero] makes it the screen's lit pane,
/// and [tile] stands it up for two entries side by side.
class FeatureCard extends StatelessWidget {
  const FeatureCard({
    required this.title,
    super.key,
    this.subtitle,
    this.emoji,
    this.icon,
    this.art,
    this.hue = PaneHue.teal,
    this.onTap,
    this.hero = false,
    this.tile = false,
  }) : assert(emoji != null || icon != null || art != null, 'Give the card its artwork'),
       assert(!(hero && tile), 'A tile is paper');

  final String title;
  final String? subtitle;

  /// Content artwork (⚔️, 🎁). Use [icon] for plain chrome.
  final String? emoji;
  final IconData? icon;

  /// Artwork of our own, drawn at the size it is given; in place of [emoji].
  final Widget Function(double size)? art;
  final PaneHue hue;
  final VoidCallback? onTap;

  /// The one card per screen drawn as glass.
  final bool hero;

  /// Half a row wide: the artwork over the words.
  final bool tile;

  /// Side of the square the artwork sits in on paper.
  static const double _art = 52;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(hue);
    final heading = Text(
      title,
      style: LammaType.displaySm.copyWith(color: hero ? pane.on : c.textPrimary),
      maxLines: tile ? 1 : 2,
      overflow: TextOverflow.ellipsis,
    );
    final line = subtitle == null
        ? null
        : Text(
            subtitle!,
            style: (tile ? LammaType.labelMd : LammaType.labelLg).copyWith(
              color: hero ? pane.onMuted : c.textSecondary,
            ),
            maxLines: tile ? 3 : null,
            overflow: tile ? TextOverflow.ellipsis : null,
          );
    final chevron = onTap == null
        ? null
        : Icon(
            LammaIcons.chevronEnd,
            size: LammaIconSize.sm,
            color: hero ? pane.onMuted : c.textMuted,
          );
    if (hero) {
      return GlassPane(
        hue: hue,
        hero: true,
        onTap: onTap,
        glowAt: AlignmentDirectional.centerStart,
        child: Row(
          children: [
            if (this.art case final draw?)
              draw(_art)
            else if (emoji != null)
              LammaEmoji(emoji!, size: _art)
            else
              Icon(icon, size: 36, color: pane.on),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [heading, ?line],
              ),
            ),
            ?chevron,
          ],
        ),
      );
    }
    final art = Container(
      width: _art,
      height: _art,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: Color.alphaBlend(pane.top.withValues(alpha: 0.12), c.surface),
        shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.lg, LammaSpace.md)),
      ),
      child: this.art != null
          ? this.art!(40)
          : emoji != null
          ? LammaEmoji(emoji!, size: 34)
          : Icon(
              icon,
              size: LammaIconSize.xl,
              color: Theme.of(context).brightness == Brightness.dark ? pane.glow : pane.top,
            ),
    );
    if (tile) {
      return GlowCard(
        onTap: onTap,
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [art, const Spacer(), ?chevron],
            ),
            const SizedBox(height: LammaSpace.md),
            heading,
            ?line,
          ],
        ),
      );
    }
    return GlowCard(
      onTap: onTap,
      padding: const EdgeInsets.all(LammaSpace.md),
      child: Row(
        children: [
          art,
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [heading, ?line]),
          ),
          ?chevron,
        ],
      ),
    );
  }
}
