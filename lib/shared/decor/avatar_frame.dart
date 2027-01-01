import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/decor_art.dart';
import 'decor_shapes.dart';

/// What a player wears around their picture.
enum AvatarFrame {
  beads('frame-beads'),
  jasmine('frame-jasmine'),
  stars('frame-stars'),
  lantern('frame-lantern'),
  gold('frame-gold');

  const AvatarFrame(this.wire);
  final String wire;

  /// Null for none, and for one this build cannot draw.
  static AvatarFrame? of(String? key) => values.where((f) => f.wire == key).firstOrNull;
}

/// Draws [frame] around a round [child] of [size]. It takes no room of its
/// own: the ornaments stand a little outside the picture, over what is there.
class FramedAvatar extends StatelessWidget {
  const FramedAvatar({required this.frame, required this.size, required this.child, super.key});

  final AvatarFrame? frame;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final f = frame;
    if (f == null) return child;
    return CustomPaint(foregroundPainter: _FramePainter(f, size), child: child);
  }
}

class _FramePainter extends CustomPainter {
  const _FramePainter(this.frame, this.avatar);

  final AvatarFrame frame;
  final double avatar;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final r = avatar / 2;
    // A face in a list is small: fewer ornaments, so each can still be read.
    final small = avatar < 40;

    void around(
      int count,
      void Function(Offset at, int i, double angle) draw, {
      double out = 1.02,
    }) {
      for (var i = 0; i < count; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / count;
        draw(centre + Offset(math.cos(a), math.sin(a)) * r * out, i, a);
      }
    }

    void ring(Color color, double width, {double out = 1}) => canvas.drawCircle(
      centre,
      r * out,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width,
    );

    switch (frame) {
      case AvatarFrame.beads:
        final count = small ? 15 : 20;
        final bead = math.pi * r * 1.02 / count;
        around(count, (at, i, _) {
          DecorShapes.bead(canvas, at, bead, DecorArt.beads[i % DecorArt.beads.length]);
        });
      case AvatarFrame.jasmine:
        ring(DecorArt.leaf, r * 0.09);
        final count = small ? 9 : 13;
        around(count, (at, _, a) => DecorShapes.jasmine(canvas, at, r * (small ? 0.25 : 0.19), a));
      case AvatarFrame.stars:
        ring(DecorArt.goldDeep, r * 0.07);
        final count = small ? 8 : 12;
        around(count, (at, i, a) {
          DecorShapes.star(canvas, at, r * (i.isEven ? 0.23 : 0.14), a + math.pi / 2);
        });
      case AvatarFrame.lantern:
        ring(DecorArt.gold, r * 0.09);
        final count = small ? 5 : 7;
        around(count, (at, i, _) {
          DecorShapes.lantern(
            canvas,
            at,
            r * (small ? 0.62 : 0.5),
            DecorArt.glass[i % DecorArt.glass.length],
          );
        }, out: 1.04);
      case AvatarFrame.gold:
        final rect = Rect.fromCircle(center: centre, radius: r * 1.02);
        canvas.drawCircle(
          centre,
          r * 1.02,
          Paint()
            ..shader = const SweepGradient(colors: DecorArt.goldSweep).createShader(rect)
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.17,
        );
        ring(DecorArt.goldLight, r * 0.03, out: 0.95);
        around(4, (at, i, a) {
          final d = r * 0.17;
          final gem = Path()
            ..moveTo(at.dx, at.dy - d)
            ..lineTo(at.dx + d, at.dy)
            ..lineTo(at.dx, at.dy + d)
            ..lineTo(at.dx - d, at.dy)
            ..close();
          canvas
            ..drawPath(gem, Paint()..color = DecorArt.glass[i.isEven ? 0 : 1])
            ..drawPath(
              gem,
              Paint()
                ..color = DecorArt.goldLight
                ..style = PaintingStyle.stroke
                ..strokeWidth = math.max(0.8, r * 0.04),
            );
        });
    }
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.frame != frame || old.avatar != avatar;
}
