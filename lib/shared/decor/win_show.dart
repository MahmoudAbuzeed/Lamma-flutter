import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/decor_art.dart';
import '../../core/theme/device_tier.dart';
import '../motion/motion_scale.dart';
import 'decor_shapes.dart';

/// What everyone in the room sees when the player who wears it wins.
enum WinDecor {
  balloons('win-balloons', 26),
  petals('win-petals', 70),
  fireworks('win-fireworks', 7),
  lanterns('win-lanterns', 16);

  const WinDecor(this.wire, this.count);
  final String wire;
  final int count;

  /// The moment that shows it best in a still picture.
  double get stillAt => this == fireworks ? 0.5 : 0.55;

  static WinDecor? of(String? key) => values.where((w) => w.wire == key).firstOrNull;
}

/// Plays a [WinDecor] over the whole screen once. Like the confetti it takes no
/// touch, and does not play under reduced motion.
abstract final class WinShow {
  static const Duration length = Duration(milliseconds: 3600);

  static void play(BuildContext context, WinDecor decor, {DeviceTier tier = DeviceTier.high}) {
    if (!context.motion.decor) return;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => IgnorePointer(
        child: _Show(decor: decor, low: tier == DeviceTier.low, onDone: () => entry.remove()),
      ),
    );
    overlay.insert(entry);
  }
}

class _Show extends StatefulWidget {
  const _Show({required this.decor, required this.low, required this.onDone});

  final WinDecor decor;
  final bool low;
  final VoidCallback onDone;

  @override
  State<_Show> createState() => _ShowState();
}

class _ShowState extends State<_Show> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this, duration: WinShow.length)
    ..forward().whenComplete(widget.onDone);
  final int _seed = math.Random().nextInt(1 << 20);

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: WinPainter(
        widget.decor,
        time: _time,
        seed: _seed,
        count: widget.low ? widget.decor.count ~/ 2 : widget.decor.count,
      ),
    ),
  );
}

/// One moment of a [WinDecor], worked out from the time alone: the shop draws a
/// still of it with a fixed [time].
class WinPainter extends CustomPainter {
  WinPainter(this.decor, {required this.time, this.seed = 3, int? count, this.scale = 1})
    : count = count ?? decor.count,
      super(repaint: time);

  final WinDecor decor;
  final Animation<double> time;
  final int seed;
  final int count;

  /// Smaller pieces for a small picture of it.
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final rnd = math.Random(seed);
    // Everything leaves gently over the last sixth.
    final fade = ((1 - t) * 6).clamp(0.0, 1.0);
    for (var i = 0; i < count; i++) {
      final a = rnd.nextDouble();
      final b = rnd.nextDouble();
      final d = rnd.nextDouble();
      switch (decor) {
        case WinDecor.balloons:
          final r = (16 + 14 * b) * scale;
          final rise = (t * (1.15 + 0.5 * d) - 0.25 * b).clamp(-0.3, 2.0);
          DecorShapes.balloon(
            canvas,
            Offset(
              a * size.width + math.sin(t * 7 + i) * 12 * scale,
              size.height * (1.1 - rise * 1.3),
            ),
            r,
            DecorArt.balloons[i % DecorArt.balloons.length],
            0.92 * fade,
          );
        case WinDecor.petals:
          final fall = t * (1.05 + 0.5 * d) - 0.35 * b;
          DecorShapes.rosePetal(
            canvas,
            Offset(
              a * size.width + math.sin(t * 6 + i) * 22 * scale,
              size.height * (fall * 1.15 - 0.05),
            ),
            (7 + 6 * b) * scale,
            t * 5 * (d - 0.5) + i,
            DecorArt.roses[i % DecorArt.roses.length].withValues(alpha: 0.9 * fade),
          );
        case WinDecor.fireworks:
          // Each bursts in its own time and its own place, the last one early
          // enough to be seen whole.
          final start = i / count * 0.68;
          final age = (t - start) / 0.32;
          if (age <= 0 || age >= 1) continue;
          final centre = Offset(size.width * (0.15 + 0.7 * a), size.height * (0.12 + 0.38 * b));
          final reach = (70 + 60 * d) * scale * Curves.easeOutCubic.transform(age);
          final color = DecorArt.sparks[i % DecorArt.sparks.length];
          final alpha = 1 - age * age;
          final fall = 46 * scale * age * age;
          for (var s = 0; s < 22; s++) {
            final angle = s * 2 * math.pi / 22;
            final far = s.isEven ? reach : reach * 0.62;
            final way = Offset(math.cos(angle), math.sin(angle));
            final at = centre + way * far + Offset(0, fall);
            final dot = (3.4 * (1 - age) + 1.6) * scale;
            // Each spark pulls a tail behind it, which thins as the burst opens.
            canvas
              ..drawLine(
                centre + way * (far * (0.45 + 0.4 * age)) + Offset(0, fall * 0.7),
                at,
                Paint()
                  ..color = color.withValues(alpha: alpha * 0.55)
                  ..strokeWidth = dot * 0.9
                  ..strokeCap = StrokeCap.round,
              )
              ..drawCircle(at, dot, Paint()..color = color.withValues(alpha: alpha));
          }
        case WinDecor.lanterns:
          final rise = t * (0.75 + 0.35 * d) - 0.2 * b;
          DecorShapes.lantern(
            canvas,
            Offset(
              a * size.width + math.sin(t * 4 + i) * 10 * scale,
              size.height * (1.1 - rise * 1.5),
            ),
            (42 + 26 * b) * scale,
            DecorArt.glass[i % DecorArt.glass.length],
            alpha: fade,
            glow: true,
          );
      }
    }
  }

  @override
  bool shouldRepaint(WinPainter old) =>
      old.decor != decor || old.seed != seed || old.count != count;
}
