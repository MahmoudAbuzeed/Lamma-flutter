import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../core/theme/device_tier.dart';
import '../../core/theme/lamma_colors.dart';
import '../../core/theme/lamma_feel.dart';
import 'cute_shapes.dart';
import 'motion_scale.dart';

/// Particle confetti drawn on one canvas by one ticker. Cheap enough for the
/// results screen; disabled under reduced motion, cut to a third on low-end devices. The look
/// picks the pieces: paper strips, or Blossom's hearts, twinkles and dots.
class ConfettiBurst {
  static void show(
    BuildContext context, {
    Offset? origin,
    int count = 120,
    Duration duration = const Duration(milliseconds: 1600),
    DeviceTier tier = DeviceTier.high,
  }) {
    if (!context.motion.decor) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    final colors = context.colors.celebration;
    final shape = context.feel.confetti;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) => IgnorePointer(
        child: _ConfettiLayer(
          colors: colors,
          shape: shape,
          origin: origin,
          count: tier == DeviceTier.low ? count ~/ 3 : count,
          duration: duration,
          onDone: () => entry.remove(),
        ),
      ),
    );
    overlay.insert(entry);
  }
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({
    required this.colors,
    required this.count,
    required this.duration,
    required this.onDone,
    this.shape = ConfettiShape.paper,
    this.origin,
  });

  final List<Color> colors;
  final ConfettiShape shape;
  final Offset? origin;
  final int count;
  final Duration duration;
  final VoidCallback onDone;

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _Particle {
  _Particle({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.color,
    required this.size,
    required this.spin,
    required this.rot,
    this.piece,
  });

  double x;
  double y;
  double vx;
  double vy;
  final Color color;
  final double size;
  final double spin;
  double rot;

  /// A [CuteShapes] path, or null for a paper strip.
  final Path? piece;
}

class _ConfettiLayerState extends State<_ConfettiLayer> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final List<_Particle> _particles = [];
  final _rnd = math.Random();
  Duration _last = Duration.zero;
  double _elapsed = 0;
  final _repaint = ValueNotifier<int>(0);
  bool _seeded = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _seed(Size size) {
    final o = widget.origin ?? Offset(size.width / 2, size.height * 0.35);
    final cute = widget.shape == ConfettiShape.hearts;
    for (var i = 0; i < widget.count; i++) {
      final angle = -math.pi / 2 + (_rnd.nextDouble() - 0.5) * math.pi * 1.2;
      final speed = 380 + _rnd.nextDouble() * 520;
      _particles.add(
        _Particle(
          x: o.dx,
          y: o.dy,
          vx: math.cos(angle) * speed,
          vy: math.sin(angle) * speed,
          color: widget.colors[_rnd.nextInt(widget.colors.length)],
          size: cute ? 9 + _rnd.nextDouble() * 9 : 6 + _rnd.nextDouble() * 6,
          // Hearts sway rather than tumble, so they stay readable as hearts.
          spin: (_rnd.nextDouble() - 0.5) * (cute ? 3 : 12),
          rot: cute ? (_rnd.nextDouble() - 0.5) * 0.8 : _rnd.nextDouble() * math.pi,
          piece: cute ? _cutePiece(i) : null,
        ),
      );
    }
    _seeded = true;
  }

  /// Half hearts, a third twinkles, the rest dots.
  static Path? _cutePiece(int i) => switch (i % 6) {
    0 || 1 || 2 => CuteShapes.heart,
    3 || 4 => CuteShapes.twinkle,
    _ => null,
  };

  void _tick(Duration now) {
    final dt = _last == Duration.zero ? 0.0 : (now - _last).inMicroseconds / 1e6;
    _last = now;
    _elapsed += dt;
    for (final p in _particles) {
      p.vy += 1400 * dt;
      p.vx *= 0.985;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.rot += p.spin * dt;
    }
    _repaint.value++;
    if (_elapsed * 1000 >= widget.duration.inMilliseconds) {
      _ticker.stop();
      widget.onDone();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!_seeded) _seed(constraints.biggest);
        final fade = (1 - (_elapsed * 1000 / widget.duration.inMilliseconds)).clamp(0.0, 1.0);
        return RepaintBoundary(
          child: CustomPaint(
            size: constraints.biggest,
            painter: _ConfettiPainter(
              _particles,
              _repaint,
              fade,
              cute: widget.shape == ConfettiShape.hearts,
            ),
          ),
        );
      },
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.particles, Listenable repaint, this.fade, {this.cute = false})
    : super(repaint: repaint);

  final List<_Particle> particles;
  final double fade;
  final bool cute;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in particles) {
      if (p.y > size.height + 20) continue;
      paint.color = p.color.withValues(alpha: fade);
      if (cute) {
        CuteShapes.draw(canvas, p.piece, Offset(p.x, p.y), p.size, p.rot, paint);
        continue;
      }
      canvas
        ..save()
        ..translate(p.x, p.y)
        ..rotate(p.rot)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.6),
            const Radius.circular(1.5),
          ),
          paint,
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) => true;
}
