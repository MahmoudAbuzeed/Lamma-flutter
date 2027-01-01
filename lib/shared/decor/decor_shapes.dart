import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../core/theme/decor_art.dart';

/// The small things the decor are made of, each drawn about its own centre.
abstract final class DecorShapes {
  static void bead(Canvas canvas, Offset at, double r, Color color) {
    canvas
      ..drawCircle(at, r, Paint()..color = color)
      ..drawCircle(at - Offset(r * 0.3, r * 0.35), r * 0.3, Paint()..color = DecorArt.shine);
  }

  static void jasmine(Canvas canvas, Offset at, double r, double turn) {
    final petal = Paint()..color = DecorArt.petal;
    final edge = Paint()
      ..color = DecorArt.petalEdge
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, r * 0.08);
    for (var i = 0; i < 5; i++) {
      final a = turn + i * 2 * math.pi / 5;
      final centre = at + Offset(math.cos(a), math.sin(a)) * r * 0.58;
      canvas
        ..save()
        ..translate(centre.dx, centre.dy)
        ..rotate(a);
      final oval = Rect.fromCenter(center: Offset.zero, width: r * 0.95, height: r * 0.6);
      canvas
        ..drawOval(oval, petal)
        ..drawOval(oval, edge)
        ..restore();
    }
    canvas.drawCircle(at, r * 0.24, Paint()..color = DecorArt.pollen);
  }

  static Path starPath(Offset at, double r, double turn) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = turn - math.pi / 2 + i * math.pi / 5;
      final p = at + Offset(math.cos(a), math.sin(a)) * (i.isEven ? r : r * 0.46);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  static void star(Canvas canvas, Offset at, double r, double turn, {Color? color}) =>
      canvas.drawPath(starPath(at, r, turn), Paint()..color = color ?? DecorArt.gold);

  /// A hanging lantern, lit from inside: [h] from its ring to its foot.
  static void lantern(
    Canvas canvas,
    Offset at,
    double h,
    Color glass, {
    double alpha = 1,
    bool glow = false,
  }) {
    Color ink(Color c) => c.withValues(alpha: c.a * alpha);
    final w = h * 0.52;
    if (glow) {
      canvas.drawCircle(
        at,
        h * 0.9,
        Paint()
          ..shader = RadialGradient(
            colors: [
              ink(DecorArt.flame).withValues(alpha: 0.4 * alpha),
              ink(DecorArt.flame).withValues(alpha: 0),
            ],
          ).createShader(Rect.fromCircle(center: at, radius: h * 0.9)),
      );
    }
    final metal = Paint()..color = ink(DecorArt.goldDeep);
    final top = at.dy - h / 2;
    final body = Path()
      ..moveTo(at.dx - w * 0.28, top + h * 0.3)
      ..lineTo(at.dx + w * 0.28, top + h * 0.3)
      ..lineTo(at.dx + w * 0.5, top + h * 0.52)
      ..lineTo(at.dx + w * 0.3, top + h * 0.86)
      ..lineTo(at.dx - w * 0.3, top + h * 0.86)
      ..lineTo(at.dx - w * 0.5, top + h * 0.52)
      ..close();
    final dome = Path()
      ..moveTo(at.dx - w * 0.32, top + h * 0.3)
      ..quadraticBezierTo(at.dx - w * 0.2, top + h * 0.12, at.dx, top + h * 0.06)
      ..quadraticBezierTo(at.dx + w * 0.2, top + h * 0.12, at.dx + w * 0.32, top + h * 0.3)
      ..close();
    canvas
      ..drawPath(body, Paint()..color = ink(glass))
      ..drawCircle(Offset(at.dx, top + h * 0.57), w * 0.2, Paint()..color = ink(DecorArt.flame))
      ..drawPath(dome, metal)
      ..drawRect(
        Rect.fromCenter(center: Offset(at.dx, top + h * 0.9), width: w * 0.74, height: h * 0.09),
        metal,
      )
      ..drawCircle(
        Offset(at.dx, top + h * 0.03),
        h * 0.05,
        Paint()
          ..color = ink(DecorArt.goldDeep)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(0.6, h * 0.03),
      );
  }

  static void balloon(Canvas canvas, Offset at, double r, Color color, double alpha) {
    final body = Paint()..color = color.withValues(alpha: alpha);
    final string = Path()
      ..moveTo(at.dx, at.dy + r * 1.25)
      ..quadraticBezierTo(at.dx + r * 0.3, at.dy + r * 1.9, at.dx - r * 0.1, at.dy + r * 2.6);
    canvas
      ..drawPath(
        string,
        Paint()
          ..color = DecorArt.shine.withValues(alpha: 0.7 * alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, r * 0.06),
      )
      ..drawOval(Rect.fromCenter(center: at, width: r * 2, height: r * 2.35), body)
      ..drawPath(
        Path()
          ..moveTo(at.dx - r * 0.16, at.dy + r * 1.34)
          ..lineTo(at.dx + r * 0.16, at.dy + r * 1.34)
          ..lineTo(at.dx, at.dy + r * 1.12)
          ..close(),
        body,
      )
      ..drawOval(
        Rect.fromCenter(center: at - Offset(r * 0.38, r * 0.5), width: r * 0.36, height: r * 0.6),
        Paint()..color = DecorArt.shine.withValues(alpha: 0.55 * alpha),
      );
  }

  static void rosePetal(Canvas canvas, Offset at, double r, double turn, Color color) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn)
      ..drawPath(
        Path()
          ..moveTo(0, -r)
          ..cubicTo(r * 0.95, -r * 0.7, r * 0.8, r * 0.7, 0, r)
          ..cubicTo(-r * 0.8, r * 0.7, -r * 0.95, -r * 0.7, 0, -r)
          ..close(),
        Paint()..color = color,
      )
      ..restore();
  }
}
