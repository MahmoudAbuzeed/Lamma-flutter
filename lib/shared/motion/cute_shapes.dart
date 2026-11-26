import 'dart:ui';

/// Unit shapes for Blossom's particles, centred on the origin and one unit across; scale the
/// canvas to the size wanted. Built once and shared.
abstract final class CuteShapes {
  static final Path heart = _heart();
  static final Path twinkle = _twinkle();

  static Path _heart() => Path()
    ..moveTo(0, 0.42)
    ..cubicTo(-0.12, 0.32, -0.5, 0.08, -0.5, -0.16)
    ..cubicTo(-0.5, -0.36, -0.36, -0.5, -0.24, -0.5)
    ..cubicTo(-0.1, -0.5, -0.02, -0.42, 0, -0.32)
    ..cubicTo(0.02, -0.42, 0.1, -0.5, 0.24, -0.5)
    ..cubicTo(0.36, -0.5, 0.5, -0.36, 0.5, -0.16)
    ..cubicTo(0.5, 0.08, 0.12, 0.32, 0, 0.42)
    ..close();

  /// A four-point star with pinched sides, the classic sparkle.
  static Path _twinkle() => Path()
    ..moveTo(0, -0.5)
    ..quadraticBezierTo(0.06, -0.06, 0.5, 0)
    ..quadraticBezierTo(0.06, 0.06, 0, 0.5)
    ..quadraticBezierTo(-0.06, 0.06, -0.5, 0)
    ..quadraticBezierTo(-0.06, -0.06, 0, -0.5)
    ..close();

  /// Draws [shape] (heart, twinkle, or null for a round dot) at [at], [size] across.
  static void draw(Canvas canvas, Path? shape, Offset at, double size, double rot, Paint paint) {
    if (shape == null) {
      canvas.drawCircle(at, size / 2, paint);
      return;
    }
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(rot)
      ..scale(size)
      ..drawPath(shape, paint)
      ..restore();
  }
}
