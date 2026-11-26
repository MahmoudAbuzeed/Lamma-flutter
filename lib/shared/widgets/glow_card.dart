import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// How a card sits on the page. [paper] is the resting state: a hairline and a contact
/// shadow. [none] is flat (rows on the play screen). [soft], [card] and [hero] add the accent
/// glow; [hero] is for one card per screen.
enum GlowLevel { none, paper, soft, card, hero }

/// The paper surface: lists, rows and anything read rather than tapped as a destination.
class GlowCard extends StatelessWidget {
  const GlowCard({
    required this.child,
    super.key,
    this.glow = GlowLevel.paper,
    this.accent,
    this.padding = const EdgeInsets.all(LammaSpace.lg),
    this.color,
    this.radius = LammaRadius.lg,
    this.onTap,
    this.border = true,
    this.gradient,
    this.borderSide,
  });

  final Widget child;
  final GlowLevel glow;
  final Color? accent;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double radius;
  final VoidCallback? onTap;
  final bool border;
  final Gradient? gradient;

  /// Overrides the computed outline (a selected card's 2 pt accent ring).
  final BorderSide? borderSide;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final lowEnd = context.motion != MotionScale.full;
    // The paper shadow is small and static, so it stays on reduced-motion and low-end devices;
    // the wide accent glows do not.
    final shadows = glow == GlowLevel.paper
        ? LammaGlow.paper(context)
        : lowEnd
        ? LammaGlow.none()
        : switch (glow) {
            GlowLevel.none || GlowLevel.paper => LammaGlow.none(),
            GlowLevel.soft => LammaGlow.soft(context, accent: accent),
            GlowLevel.card => LammaGlow.card(context, accent: accent),
            GlowLevel.hero => LammaGlow.hero(context, accent: accent),
          };
    final borderColor = switch (glow) {
      GlowLevel.hero => (accent ?? c.saffron).withValues(alpha: 0.4),
      GlowLevel.paper => c.hairline,
      _ => c.outline,
    };
    final box = Container(
      decoration: ShapeDecoration(
        color: gradient == null ? (color ?? c.surface) : null,
        gradient: gradient,
        shape: LammaShape.squircle(
          radius + context.feel.radiusBoost,
          side: borderSide ?? (border ? BorderSide(color: borderColor) : BorderSide.none),
        ),
        shadows: shadows,
      ),
      child: Padding(padding: padding, child: child),
    );
    if (onTap == null) return box;
    return Squishy(onTap: onTap, pressedScale: 0.97, child: box);
  }
}
