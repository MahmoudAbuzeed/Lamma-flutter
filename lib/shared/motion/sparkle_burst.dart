import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/lamma_colors.dart';
import '../../core/theme/lamma_feel.dart';
import 'cute_shapes.dart';
import 'motion_scale.dart';

/// A short twinkle where a right answer lands: a dozen sparkles thrown out from the widget
/// that calls it, gone in 600 ms. Only in a look that asks for it, and only with full motion.
/// It sits in the root overlay, so the screen under it never rebuilds.
abstract final class SparkleBurst {
  static const Duration duration = Duration(milliseconds: 600);

  /// Bursts from the centre of [context]'s own box.
  static void fromWidget(BuildContext context) {
    if (!context.mounted || !context.feel.sparkleOnCorrect || !context.motion.decor) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return;
    show(context, box.localToGlobal(box.size.center(Offset.zero)));
  }

  static void show(BuildContext context, Offset origin) {
    if (!context.feel.sparkleOnCorrect || !context.motion.decor) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final c = context.colors;
    final colors = [c.saffron, c.xpSparkle, c.coinShine, c.lilac, const Color(0xFFFFFFFF)];
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _SparkleLayer(origin: origin, colors: colors, onDone: () => entry.remove()),
      ),
    );
    overlay.insert(entry);
  }
}

class _SparkleLayer extends StatefulWidget {
  const _SparkleLayer({required this.origin, required this.colors, required this.onDone});

  final Offset origin;
  final List<Color> colors;
  final VoidCallback onDone;

  @override
  State<_SparkleLayer> createState() => _SparkleLayerState();
}

class _SparkleLayerState extends State<_SparkleLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: SparkleBurst.duration,
  );
  late final List<_Spark> _sparks;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random();
    const count = 12;
    _sparks = [
      for (var i = 0; i < count; i++)
        _Spark(
          angle: i * 2 * math.pi / count + (rnd.nextDouble() - 0.5) * 0.4,
          reach: 28 + rnd.nextDouble() * 34,
          size: 7 + rnd.nextDouble() * 8,
          color: widget.colors[i % widget.colors.length],
          heart: i % 4 == 0,
        ),
    ];
    _ctrl.forward().whenComplete(widget.onDone);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: _SparklePainter(_ctrl, widget.origin, _sparks),
    ),
  );
}

class _Spark {
  const _Spark({
    required this.angle,
    required this.reach,
    required this.size,
    required this.color,
    required this.heart,
  });

  final double angle;
  final double reach;
  final double size;
  final Color color;
  final bool heart;
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.t, this.origin, this.sparks) : super(repaint: t);

  final Animation<double> t;
  final Offset origin;
  final List<_Spark> sparks;

  @override
  void paint(Canvas canvas, Size size) {
    final v = t.value;
    final out = Curves.easeOutCubic.transform(v);
    // Grow in the first third, shrink away after.
    final scale = v < 0.3 ? Curves.easeOutBack.transform(v / 0.3) : 1 - (v - 0.3) / 0.7;
    final paint = Paint();
    for (final s in sparks) {
      paint.color = s.color.withValues(alpha: (1 - v * 0.6).clamp(0.0, 1.0));
      final at = origin + Offset(math.cos(s.angle), math.sin(s.angle)) * (s.reach * out);
      CuteShapes.draw(
        canvas,
        s.heart ? CuteShapes.heart : CuteShapes.twinkle,
        at,
        s.size * scale.clamp(0.0, 1.2),
        s.heart ? 0 : v * 1.2,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.origin != origin || old.sparks != sparks;
}
