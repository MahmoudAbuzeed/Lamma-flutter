import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// A pane of lantern glass: a jewel-toned surface lit from inside, with the eight-point
/// lattice etched into it. For the one or two things on a screen that ask to be tapped;
/// everything else sits on paper ([GlowCard]).
class GlassPane extends StatelessWidget {
  const GlassPane({
    required this.hue,
    required this.child,
    super.key,
    this.radius = LammaRadius.lg,
    this.padding = const EdgeInsets.all(LammaSpace.lg),
    this.onTap,
    this.lattice = true,
    this.hero = false,
    this.shadow = true,
    this.glowAt = AlignmentDirectional.centerEnd,
  });

  final PaneHue hue;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool lattice;

  /// The screen's one large pane: a deeper pool of light under it.
  final bool hero;
  final bool shadow;

  /// Where the light sits, normally behind the artwork.
  final AlignmentGeometry glowAt;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(hue);
    final direction = Directionality.of(context);
    final shape = LammaShape.squircle(radius + context.feel.radiusBoost);
    final lit = shadow && context.motion.decor;
    final box = DecoratedBox(
      decoration: ShapeDecoration(
        shape: shape,
        gradient: pane.gradient,
        shadows: lit ? LammaGlow.pane(context, pane, hero: hero) : LammaGlow.none(),
      ),
      child: ClipPath(
        clipper: ShapeBorderClipper(shape: shape, textDirection: direction),
        child: Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _PanePainter(
                    pane: pane,
                    glowAt: glowAt.resolve(direction),
                    lattice: lattice,
                    shape: shape,
                    direction: direction,
                  ),
                ),
              ),
            ),
            Padding(
              padding: padding,
              child: IconTheme.merge(
                data: IconThemeData(color: pane.on),
                child: DefaultTextStyle.merge(
                  style: TextStyle(color: pane.on),
                  child: child,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (onTap == null) return box;
    return Squishy(onTap: onTap, pressedScale: 0.97, child: box);
  }
}

class _PanePainter extends CustomPainter {
  const _PanePainter({
    required this.pane,
    required this.glowAt,
    required this.lattice,
    required this.shape,
    required this.direction,
  });

  final PanePalette pane;
  final Alignment glowAt;
  final bool lattice;
  final ShapeBorder shape;
  final TextDirection direction;

  /// Distance between star centres.
  static const double _pitch = 44;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final centre = glowAt.alongSize(size);
    final reach = math.max(size.shortestSide * 0.95, 96).toDouble();

    canvas.drawRect(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [pane.glow.withValues(alpha: 0.42), pane.glow.withValues(alpha: 0)],
        ).createShader(Rect.fromCircle(center: centre, radius: reach)),
    );

    if (lattice) {
      // Two squares a quarter-turn apart make the star; tips touch across the grid. The
      // lines are brightest near the light and gone by the far edge, where the text sits.
      const r = _pitch / 2;
      const a = r / math.sqrt2;
      final path = Path();
      final cols = (size.width / _pitch).ceil() + 1;
      final rows = (size.height / _pitch).ceil() + 1;
      final dx = (size.width - (cols - 1) * _pitch) / 2;
      final dy = (size.height - (rows - 1) * _pitch) / 2;
      for (var i = 0; i < cols; i++) {
        for (var j = 0; j < rows; j++) {
          final c = Offset(dx + i * _pitch, dy + j * _pitch);
          path
            ..addPolygon([
              c.translate(0, -r),
              c.translate(r, 0),
              c.translate(0, r),
              c.translate(-r, 0),
            ], true)
            ..addRect(Rect.fromCenter(center: c, width: 2 * a, height: 2 * a));
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..shader = RadialGradient(
            colors: [pane.on.withValues(alpha: 0.2), pane.on.withValues(alpha: 0.03)],
          ).createShader(Rect.fromCircle(center: centre, radius: size.longestSide * 0.9)),
      );
    }

    // The bevel where glass meets its frame: light along the top edge only.
    canvas.drawPath(
      shape.getInnerPath(rect.deflate(0.75), textDirection: direction),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0)],
          stops: const [0, 0.45],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_PanePainter old) =>
      old.pane != pane ||
      old.glowAt != glowAt ||
      old.lattice != lattice ||
      old.shape != shape ||
      old.direction != direction;
}
