import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/lamma_colors.dart';
import '../../core/theme/lamma_feel.dart';
import 'cute_shapes.dart';
import 'motion_scale.dart';

/// Hearts, twinkles and bubbles drifting slowly up behind a screen. Drawn only in a look with
/// [LammaFeel.ambient] and with full motion; a screen opts in through `LammaBackground`,
/// and play screens never do. One ticker on one canvas; it stops while its route is covered
/// (the ticker follows [TickerMode]).
class AmbientSparkles extends StatelessWidget {
  const AmbientSparkles({super.key, this.count = 14});

  final int count;

  @override
  Widget build(BuildContext context) {
    if (!context.feel.ambient || !context.motion.decor) return const SizedBox.shrink();
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: _Drift(
          count: count,
          colors: [c.saffron, c.lilac, c.coral, c.xpSparkle],
          alpha: dark ? 0.32 : 0.24,
        ),
      ),
    );
  }
}

class _Drift extends StatefulWidget {
  const _Drift({required this.count, required this.colors, required this.alpha});

  final int count;
  final List<Color> colors;
  final double alpha;

  @override
  State<_Drift> createState() => _DriftState();
}

class _Mote {
  _Mote(math.Random rnd, int i)
    : x = rnd.nextDouble(),
      y = rnd.nextDouble(),
      speed = 0.018 + rnd.nextDouble() * 0.03,
      sway = 6 + rnd.nextDouble() * 14,
      phase = rnd.nextDouble() * math.pi * 2,
      size = 8 + rnd.nextDouble() * 12,
      kind = i % 3;

  /// Position as a fraction of the canvas.
  final double x;
  double y;

  /// Canvas heights per second.
  final double speed;
  final double sway;
  final double phase;
  final double size;

  /// 0 heart, 1 twinkle, 2 bubble.
  final int kind;
}

class _DriftState extends State<_Drift> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  late final List<_Mote> _motes;
  final _clock = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random();
    _motes = [for (var i = 0; i < widget.count; i++) _Mote(rnd, i)];
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    for (final m in _motes) {
      m.y -= m.speed * dt;
      if (m.y < -0.08) m.y += 1.16;
    }
    _clock.value += dt;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _DriftPainter(_motes, _clock, widget.colors, widget.alpha),
  );
}

class _DriftPainter extends CustomPainter {
  _DriftPainter(this.motes, this.clock, this.colors, this.alpha) : super(repaint: clock);

  final List<_Mote> motes;
  final ValueNotifier<double> clock;
  final List<Color> colors;
  final double alpha;

  @override
  void paint(Canvas canvas, Size size) {
    final t = clock.value;
    final fill = Paint();
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final (i, m) in motes.indexed) {
      final color = colors[i % colors.length];
      final at = Offset(m.x * size.width + math.sin(t * 0.8 + m.phase) * m.sway, m.y * size.height);
      // Twinkles breathe; hearts and bubbles hold steady.
      final glint = m.kind == 1 ? 0.6 + 0.4 * math.sin(t * 2.4 + m.phase) : 1.0;
      switch (m.kind) {
        case 0:
          fill.color = color.withValues(alpha: alpha);
          CuteShapes.draw(canvas, CuteShapes.heart, at, m.size, math.sin(t + m.phase) * 0.2, fill);
        case 1:
          fill.color = color.withValues(alpha: alpha * glint);
          CuteShapes.draw(canvas, CuteShapes.twinkle, at, m.size * glint, 0, fill);
        default:
          ring.color = color.withValues(alpha: alpha);
          canvas.drawCircle(at, m.size / 2, ring);
      }
    }
  }

  @override
  bool shouldRepaint(_DriftPainter old) => old.colors != colors || old.alpha != alpha;
}
