import 'package:flutter/material.dart';

/// Paints a fill that sweeps across the box in the text direction. Used by
/// the correct-answer hit on rows and options; transform/opacity-free and
/// cheap enough for the play screen.
class SweepFill extends StatelessWidget {
  const SweepFill({
    required this.progress,
    required this.color,
    required this.borderRadius,
    super.key,
    this.child,
  });

  /// 0 = nothing, 1 = fully filled.
  final double progress;
  final Color color;
  final BorderRadius borderRadius;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return ClipRRect(
      borderRadius: borderRadius,
      child: CustomPaint(
        painter: _SweepPainter(progress: progress, color: color, rtl: rtl),
        child: child,
      ),
    );
  }
}

class _SweepPainter extends CustomPainter {
  _SweepPainter({required this.progress, required this.color, required this.rtl});

  final double progress;
  final Color color;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final w = size.width * progress.clamp(0, 1);
    final rect = rtl
        ? Rect.fromLTWH(size.width - w, 0, w, size.height)
        : Rect.fromLTWH(0, 0, w, size.height);
    final paint = Paint()
      ..shader = LinearGradient(
        begin: rtl ? Alignment.centerRight : Alignment.centerLeft,
        end: rtl ? Alignment.centerLeft : Alignment.centerRight,
        colors: [
          color,
          color.withValues(alpha: color.a * 0.7),
        ],
      ).createShader(rect);
    canvas.drawRect(rect, paint);
  }

  @override
  bool shouldRepaint(_SweepPainter old) =>
      old.progress != progress || old.color != color || old.rtl != rtl;
}
