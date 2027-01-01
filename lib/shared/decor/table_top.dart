import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/decor_art.dart';
import 'decor_shapes.dart';

/// What a room is laid on: the decor of whoever hosts it.
enum TableDecor {
  gingham('table-gingham'),
  copper('table-copper'),
  rooftop('table-rooftop'),
  khayamiya('table-khayamiya');

  const TableDecor(this.wire);
  final String wire;

  static TableDecor? of(String? key) => values.where((t) => t.wire == key).firstOrNull;
}

/// Lays [decor] under a whole screen. It is drawn faint, over the screen's own
/// ground, so text that stands on no card is still read. Nothing moves.
class TableTop extends StatelessWidget {
  const TableTop({required this.decor, required this.child, super.key});

  final TableDecor? decor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = decor;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.passthrough,
      children: [
        // The layer stays when there is no cloth: a host who changes it must not rebuild the
        // screen on it from nothing.
        if (l == null)
          const SizedBox.shrink()
        else
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: CustomPaint(painter: TablePainter(l, strength: dark ? 0.26 : 0.2)),
              ),
            ),
          ),
        child,
      ],
    );
  }
}

class TablePainter extends CustomPainter {
  const TablePainter(this.decor, {this.strength = 1});

  final TableDecor decor;

  /// 1 in the shop, where the cloth is the picture; faint under a screen.
  final double strength;

  Color _ink(Color c, [double of = 1]) => c.withValues(alpha: (strength * of).clamp(0, 1));

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    final unit = math.min(size.shortestSide / 6, 44.0);
    switch (decor) {
      case TableDecor.gingham:
        final paint = Paint()..color = _ink(DecorArt.gingham, 0.55);
        for (var x = 0.0; x < size.width; x += unit) {
          canvas.drawRect(Rect.fromLTWH(x, 0, unit / 2, size.height), paint);
        }
        for (var y = 0.0; y < size.height; y += unit) {
          canvas.drawRect(Rect.fromLTWH(0, y, size.width, unit / 2), paint);
        }
      case TableDecor.copper:
        final centre = Offset(size.width / 2, size.height * 0.42);
        final reach = size.longestSide * 0.72;
        canvas.drawRect(Offset.zero & size, Paint()..color = _ink(DecorArt.copper, 0.7));
        final line = Paint()
          ..color = _ink(DecorArt.copperLight)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1, unit * 0.06);
        for (var r = unit; r < reach; r += unit) {
          canvas.drawCircle(centre, r, line);
          final petals = (r / unit).round() * 8;
          for (var i = 0; i < petals; i++) {
            final a = i * 2 * math.pi / petals;
            canvas.drawCircle(
              centre + Offset(math.cos(a), math.sin(a)) * (r + unit / 2),
              unit * 0.16,
              line,
            );
          }
        }
      case TableDecor.rooftop:
        final sky = Offset.zero & size;
        canvas.drawRect(
          sky,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [_ink(DecorArt.night), _ink(DecorArt.nightLight, 0.5)],
            ).createShader(sky),
        );
        final rnd = math.Random(7);
        for (var i = 0; i < 70; i++) {
          DecorShapes.star(
            canvas,
            Offset(rnd.nextDouble() * size.width, rnd.nextDouble() * size.height * 0.8),
            unit * (0.04 + rnd.nextDouble() * 0.08),
            rnd.nextDouble(),
            color: _ink(DecorArt.moon),
          );
        }
        final moon = Path()
          ..addOval(
            Rect.fromCircle(center: Offset(size.width * 0.8, unit * 1.3), radius: unit * 0.6),
          );
        final bite = Path()
          ..addOval(
            Rect.fromCircle(
              center: Offset(size.width * 0.8 + unit * 0.28, unit * 1.15),
              radius: unit * 0.52,
            ),
          );
        canvas.drawPath(
          Path.combine(PathOperation.difference, moon, bite),
          Paint()..color = _ink(DecorArt.moon),
        );
        // The roofs of the street, along the bottom.
        final roofs = Path()..moveTo(0, size.height);
        var x = 0.0;
        while (x < size.width) {
          final w = unit * (0.7 + rnd.nextDouble() * 0.9);
          final h = unit * (0.6 + rnd.nextDouble() * 1.1);
          roofs
            ..lineTo(x, size.height - h)
            ..lineTo(x + w, size.height - h);
          x += w;
        }
        roofs
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(roofs, Paint()..color = _ink(DecorArt.night));
      case TableDecor.khayamiya:
        // An eight-point star in each square, as the tent makers sew them.
        final step = unit * 1.6;
        var row = 0;
        for (var y = step / 2; y < size.height + step; y += step, row++) {
          var col = 0;
          for (var x = step / 2; x < size.width + step; x += step, col++) {
            final at = Offset(x, y);
            final color = DecorArt.khayamiya[(row + col) % DecorArt.khayamiya.length];
            final other = DecorArt.khayamiya[(row + col + 2) % DecorArt.khayamiya.length];
            for (final turn in const [0.0, math.pi / 4]) {
              canvas
                ..save()
                ..translate(at.dx, at.dy)
                ..rotate(turn)
                ..drawRect(
                  Rect.fromCenter(center: Offset.zero, width: step * 0.6, height: step * 0.6),
                  Paint()..color = _ink(color, 0.75),
                )
                ..restore();
            }
            canvas
              ..drawCircle(at, step * 0.17, Paint()..color = _ink(other))
              ..drawCircle(
                at + Offset(step / 2, step / 2),
                step * 0.09,
                Paint()..color = _ink(DecorArt.gold),
              );
          }
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TablePainter old) => old.decor != decor || old.strength != strength;
}
