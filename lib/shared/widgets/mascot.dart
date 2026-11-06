import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Nour's moods; the flame is the face.
enum MascotMood { idle, happy, sad, thinking, celebrate, sleepy }

/// "Nour" (نور), a brass street lantern with a face in the glass. Procedural
/// painter so it ships without art assets; a Rive version can replace it
/// behind the same widget.
class Mascot extends StatefulWidget {
  const Mascot({super.key, this.mood = MascotMood.idle, this.size = 120, this.animate = true});

  final MascotMood mood;
  final double size;
  final bool animate;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  late final AnimationController _blink = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 160),
  );
  late final AnimationController _mood = AnimationController(vsync: this, duration: Motion.bouncy);
  final _rnd = math.Random();
  Timer? _blinkTimer;

  @override
  void initState() {
    super.initState();
    _mood.value = 1;
    _scheduleBlink();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = widget.animate && context.motion.decor;
    if (animate) {
      if (!_bob.isAnimating) _bob.repeat();
    } else {
      _bob.stop();
    }
  }

  @override
  void didUpdateWidget(Mascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mood != widget.mood) _mood.forward(from: 0);
  }

  void _scheduleBlink() {
    _blinkTimer = Timer(Duration(milliseconds: 2500 + _rnd.nextInt(3000)), () {
      if (!mounted) return;
      if (context.motion.decor) _blink.forward().then((_) => _blink.reverse());
      _scheduleBlink();
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _bob.dispose();
    _blink.dispose();
    _mood.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Centered so a stretching parent (dialog content, a stretched Column) can't distort the
    // drawing; with loose constraints this sizes to the mascot itself.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: RepaintBoundary(
        child: SizedBox(
          width: widget.size,
          height: widget.size * 1.25,
          child: AnimatedBuilder(
            animation: Listenable.merge([_bob, _blink, _mood]),
            builder: (context, _) => CustomPaint(
              painter: _MascotPainter(
                mood: widget.mood,
                bob: _bob.value,
                blink: _blink.value,
                moodT: Curves.easeOutBack.transform(_mood.value),
                brass: c.coin,
                brassDark: c.coinShade,
                glass: c.surfaceRaised,
                flame: c.flameStart,
                flameHot: c.flameMid,
                ember: c.lilac,
                face: c.textPrimary,
                glow: c.coin,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter({
    required this.mood,
    required this.bob,
    required this.blink,
    required this.moodT,
    required this.brass,
    required this.brassDark,
    required this.glass,
    required this.flame,
    required this.flameHot,
    required this.ember,
    required this.face,
    required this.glow,
  });

  final MascotMood mood;
  final double bob;
  final double blink;
  final double moodT;
  final Color brass;
  final Color brassDark;
  final Color glass;
  final Color flame;
  final Color flameHot;
  final Color ember;
  final Color face;
  final Color glow;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final dy = math.sin(bob * math.pi * 2) * h * 0.015;
    canvas.translate(0, dy);
    final cx = w / 2;
    final bodyRect = Rect.fromLTWH(w * 0.14, h * 0.2, w * 0.72, h * 0.6);

    // Halo.
    final intensity = switch (mood) {
      MascotMood.celebrate => 1.0,
      MascotMood.happy => 0.8,
      MascotMood.idle => 0.55,
      MascotMood.thinking => 0.45,
      MascotMood.sleepy => 0.25,
      MascotMood.sad => 0.2,
    };
    canvas.drawCircle(
      Offset(cx, h * 0.5),
      w * (0.42 + 0.12 * intensity * moodT),
      Paint()
        ..color = glow.withValues(alpha: 0.18 * intensity)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // Hook and cap.
    final brassPaint = Paint()..color = brass;
    final darkPaint = Paint()..color = brassDark;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, h * 0.1), radius: w * 0.09),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = brassDark
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.035
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.3, h * 0.13, w * 0.4, h * 0.09),
        Radius.circular(w * 0.05),
      ),
      brassPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.2, h * 0.2, w * 0.6, h * 0.05),
        Radius.circular(w * 0.03),
      ),
      darkPaint,
    );

    // Glass body.
    final glassRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.2));
    canvas.drawRRect(glassRRect, Paint()..color = glass);
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..color = brass
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.03,
    );
    // Side bars.
    for (final x in [w * 0.32, w * 0.68]) {
      canvas.drawLine(
        Offset(x, h * 0.22),
        Offset(x, h * 0.78),
        Paint()
          ..color = brass.withValues(alpha: 0.35)
          ..strokeWidth = w * 0.015,
      );
    }

    // Flame (the face lives in it).
    final flameCenter = Offset(cx, h * 0.52);
    final flameScale = switch (mood) {
      MascotMood.celebrate => 1.25,
      MascotMood.happy => 1.1,
      MascotMood.sad => 0.8,
      MascotMood.sleepy => 0.7,
      _ => 1.0,
    };
    final s = (0.85 + 0.15 * moodT) * flameScale * w * 0.2;
    final flicker = 1 + math.sin(bob * math.pi * 6) * 0.03;
    final flameColor = mood == MascotMood.sad ? ember : flame;
    final path = Path()
      ..moveTo(flameCenter.dx, flameCenter.dy - s * 1.5 * flicker)
      ..quadraticBezierTo(
        flameCenter.dx + s * 1.1,
        flameCenter.dy - s * 0.3,
        flameCenter.dx,
        flameCenter.dy + s,
      )
      ..quadraticBezierTo(
        flameCenter.dx - s * 1.1,
        flameCenter.dy - s * 0.3,
        flameCenter.dx,
        flameCenter.dy - s * 1.5 * flicker,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = flameColor.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(path, Paint()..color = flameColor);
    final inner = Path()
      ..moveTo(flameCenter.dx, flameCenter.dy - s * 0.7)
      ..quadraticBezierTo(
        flameCenter.dx + s * 0.55,
        flameCenter.dy,
        flameCenter.dx,
        flameCenter.dy + s * 0.75,
      )
      ..quadraticBezierTo(
        flameCenter.dx - s * 0.55,
        flameCenter.dy,
        flameCenter.dx,
        flameCenter.dy - s * 0.7,
      )
      ..close();
    canvas.drawPath(
      inner,
      Paint()..color = (mood == MascotMood.sad ? ember : flameHot).withValues(alpha: 0.9),
    );

    // Eyes.
    final eyeY = flameCenter.dy - s * 0.05;
    final eyeDx = s * 0.32;
    final eyeH = s * 0.22 * (1 - blink) * (mood == MascotMood.sleepy ? 0.35 : 1);
    final eyePaint = Paint()..color = const Color(0xFF2A1A00);
    for (final sign in [-1, 1]) {
      final ex = flameCenter.dx + sign * eyeDx;
      if (mood == MascotMood.happy || mood == MascotMood.celebrate) {
        // Closed-happy arcs.
        canvas.drawArc(
          Rect.fromCenter(center: Offset(ex, eyeY), width: s * 0.3, height: s * 0.3),
          math.pi,
          math.pi,
          false,
          Paint()
            ..color = eyePaint.color
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.08
            ..strokeCap = StrokeCap.round,
        );
      } else {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(ex, eyeY), width: s * 0.16, height: math.max(eyeH, 0.5)),
          eyePaint,
        );
      }
    }
    // Mouth.
    final mouthY = flameCenter.dy + s * 0.32;
    final mouthPaint = Paint()
      ..color = eyePaint.color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.07
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case MascotMood.happy:
      case MascotMood.celebrate:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, mouthY - s * 0.05), width: s * 0.5, height: s * 0.35),
          0,
          math.pi,
          false,
          mouthPaint,
        );
      case MascotMood.sad:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, mouthY + s * 0.15), width: s * 0.4, height: s * 0.3),
          math.pi,
          math.pi,
          false,
          mouthPaint,
        );
      case MascotMood.thinking:
        canvas.drawLine(
          Offset(cx - s * 0.15, mouthY),
          Offset(cx + s * 0.2, mouthY - s * 0.06),
          mouthPaint,
        );
      case MascotMood.sleepy:
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, mouthY), width: s * 0.18, height: s * 0.22),
          eyePaint,
        );
      case MascotMood.idle:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, mouthY - s * 0.02), width: s * 0.3, height: s * 0.18),
          0,
          math.pi,
          false,
          mouthPaint,
        );
    }

    // Base.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.22, h * 0.78, w * 0.56, h * 0.07),
        Radius.circular(w * 0.04),
      ),
      brassPaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.34, h * 0.85, w * 0.32, h * 0.06),
        Radius.circular(w * 0.03),
      ),
      darkPaint,
    );

    // Celebration sparkles.
    if (mood == MascotMood.celebrate) {
      final sp = Paint()..color = flame.withValues(alpha: 0.9 * moodT);
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3 + bob * math.pi * 2;
        final r = w * (0.5 + 0.06 * math.sin(bob * math.pi * 4 + i));
        final p = Offset(cx + math.cos(a) * r, h * 0.5 + math.sin(a) * r * 0.8);
        _star(canvas, p, w * 0.03, sp);
      }
    }
  }

  void _star(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final rr = i.isEven ? r : r * 0.4;
      final a = i * math.pi / 4;
      final p = Offset(c.dx + math.cos(a) * rr, c.dy + math.sin(a) * rr);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    canvas.drawPath(path..close(), paint);
  }

  @override
  bool shouldRepaint(_MascotPainter old) =>
      old.mood != mood ||
      old.bob != bob ||
      old.blink != blink ||
      old.moodT != moodT ||
      old.flame != flame;
}
