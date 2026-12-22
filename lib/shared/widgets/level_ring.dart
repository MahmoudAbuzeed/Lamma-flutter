import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Wraps an avatar in the player's level: a ring filled by progress to the next level and
/// the level number on a badge at the bottom corner.
class LevelRing extends StatelessWidget {
  const LevelRing({
    required this.level,
    required this.progress,
    required this.child,
    super.key,
    this.stroke = 3,
    this.gap = 3,
    this.trackColor,
    this.borderColor,
    this.badgeColor,
    this.badgeTextColor,
  });

  final int level;

  /// 0..1 through the current level.
  final double progress;
  final Widget child;
  final double stroke;
  final double gap;

  /// The unfilled part of the ring; set it when the ring sits on a glass pane.
  final Color? trackColor;

  /// The rim that separates the level badge from what is behind it; the page by default.
  final Color? borderColor;

  /// The level badge; brand teal with its on-colour by default.
  final Color? badgeColor;
  final Color? badgeTextColor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        // Sweeps to a new fraction (XP earned in a play); the first build starts filled.
        TweenAnimationBuilder<double>(
          tween: Tween(end: progress.clamp(0.0, 1.0)),
          duration: context.motion.structure ? Motion.celebrate : Duration.zero,
          curve: Motion.standard,
          builder: (context, value, ringed) => CustomPaint(
            painter: _RingPainter(
              progress: value,
              stroke: stroke,
              track: trackColor ?? c.outline,
              fill: c.coin,
              clockwise: !rtl,
            ),
            child: ringed,
          ),
          child: Padding(padding: EdgeInsets.all(stroke + gap), child: child),
        ),
        PositionedDirectional(
          bottom: -4,
          end: -4,
          child: DecoratedBox(
            decoration: ShapeDecoration(
              color: badgeColor ?? c.saffron,
              shape: StadiumBorder(side: BorderSide(color: borderColor ?? c.canvas, width: 2)),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              child: Text(
                '$level',
                textDirection: TextDirection.ltr,
                style: LammaType.statSm.copyWith(color: badgeTextColor ?? c.onSaffron, height: 1.3),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.progress,
    required this.stroke,
    required this.track,
    required this.fill,
    required this.clockwise,
  });

  final double progress;
  final double stroke;
  final Color track;
  final Color fill;
  final bool clockwise;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);
    if (progress <= 0) return;
    final sweep = 2 * math.pi * progress * (clockwise ? 1 : -1);
    canvas.drawArc(rect, -math.pi / 2, sweep, false, paint..color = fill);
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress ||
      old.stroke != stroke ||
      old.track != track ||
      old.fill != fill ||
      old.clockwise != clockwise;
}
