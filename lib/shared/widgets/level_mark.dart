import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../motion/motion.dart';

/// The picture of a level: three steps, as many of them filled as the level is hard, and a
/// die for random. [progress] plays it in, the steps springing up one after the other and the
/// die tumbling to a stop; without it the picture is whole and still.
class LevelMark extends StatelessWidget {
  const LevelMark(this.level, {required this.color, super.key, this.size = 20, this.progress});

  final PlayDifficulty level;
  final Color color;
  final double size;
  final Animation<double>? progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _LevelMarkPainter(level: level, color: color, progress: progress),
      ),
    ),
  );
}

class _LevelMarkPainter extends CustomPainter {
  _LevelMarkPainter({required this.level, required this.color, required this.progress})
    : super(repaint: progress);

  final PlayDifficulty level;
  final Color color;
  final Animation<double>? progress;

  static const _heights = [0.42, 0.68, 0.94];

  /// The faces the die shows while it tumbles; it rests on the last.
  static const _faces = [2, 6, 3, 1, 4, 5];

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress?.value ?? 1;
    if (level == PlayDifficulty.random) {
      _die(canvas, size, t);
    } else {
      _steps(canvas, size, t, level.index + 1);
    }
  }

  void _steps(Canvas canvas, Size size, double t, int filled) {
    final width = size.width * 0.24;
    final gap = (size.width - width * 3) / 2;
    final empty = Paint()..color = color.withValues(alpha: color.a * 0.26);
    final full = Paint()..color = color;
    for (var i = 0; i < 3; i++) {
      final height = size.height * _heights[i];
      final left = i * (width + gap);
      void bar(double h, Paint paint) => canvas.drawRRect(
        RRect.fromLTRBR(
          left,
          size.height - h,
          left + width,
          size.height,
          Radius.circular(width / 2),
        ),
        paint,
      );
      bar(height, empty);
      if (i >= filled) continue;
      final at = ((t - i * 0.2) / 0.6).clamp(0.0, 1.0);
      if (at > 0) bar(math.max(width, height * Motion.back.transform(at)), full);
    }
  }

  void _die(Canvas canvas, Size size, double t) {
    final side = size.width * 0.82;
    final settle = Motion.back.transform(t);
    // Two turns to the resting tilt, with a hop on the way.
    final angle = -0.21 - (1 - settle) * 2 * math.pi;
    final hop = math.sin(t * math.pi) * size.height * 0.16;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2 - hop)
      ..rotate(angle);
    final stroke = size.width * 0.1;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: Offset.zero, radius: (side - stroke) / 2),
        Radius.circular(side * 0.26),
      ),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final face = _faces[math.min((t * _faces.length).floor(), _faces.length - 1)];
    final pip = Paint()..color = color;
    final d = side * 0.22;
    for (final (x, y) in _pips(face)) {
      canvas.drawCircle(Offset(x * d, y * d), side * 0.085, pip);
    }
    canvas.restore();
  }

  static List<(double, double)> _pips(int face) => [
    if (face.isOdd) (0, 0),
    if (face > 1) ...[(-1, -1), (1, 1)],
    if (face > 3) ...[(1, -1), (-1, 1)],
    if (face == 6) ...[(-1, 0), (1, 0)],
  ];

  @override
  bool shouldRepaint(_LevelMarkPainter old) =>
      old.level != level || old.color != color || old.progress != progress;
}
