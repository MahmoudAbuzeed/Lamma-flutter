import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Nour's moods; the flame is the face.
enum MascotMood { idle, happy, sad, thinking, celebrate, sleepy, wave, wow, oops, cheer }

/// What Nour wears for a play mode. Drawn over the lantern; nothing for plain modes.
enum MascotCostume {
  none,
  speed,
  minefield,
  wager,
  suddenDeath,
  bingo,
  live,
  showdown;

  /// Costume for an official mode slug; unknown slugs wear nothing.
  static MascotCostume forSlug(String? slug) => switch (slug) {
    'speed-run' => speed,
    'minefield' => minefield,
    'wager-party' => wager,
    'sudden-death' => suddenDeath,
    'trivia-bingo' => bingo,
    'live-5' => live,
    'showdown' => showdown,
    _ => none,
  };
}

/// Theme colours the painter draws with. A record, so a theme change repaints.
typedef MascotPalette = ({
  Color brass,
  Color brassDark,
  Color glass,
  Color flame,
  Color flameHot,
  Color ember,
  Color face,
  Color glow,
  Color coral,
  Color lagoon,
  Color correct,
  Color onCoral,
});

/// "Nour" (نور), a brass street lantern with a face in the glass. Procedural
/// painter so it ships without art assets; a Rive version can replace it
/// behind the same widget.
///
/// Alive, Nour floats and sways from the hook, the flame dances and lights the
/// glass from inside, embers rise, the eyes blink and glance about, and each
/// mood sets the tempo. With [animate] false (or reduced motion) the lantern
/// owns no tickers and no timers, so dozens of static copies on one screen cost
/// nothing per frame.
class Mascot extends StatefulWidget {
  const Mascot({
    super.key,
    this.mood = MascotMood.idle,
    this.size = 120,
    this.animate = true,
    this.costume = MascotCostume.none,
  });

  final MascotMood mood;
  final double size;
  final bool animate;
  final MascotCostume costume;

  @override
  State<Mascot> createState() => _MascotState();
}

class _MascotState extends State<Mascot> with TickerProviderStateMixin {
  AnimationController? _loop;
  AnimationController? _blink;
  AnimationController? _glance;
  AnimationController? _mood;
  AnimationController? _light;
  final _rnd = math.Random();
  Timer? _blinkTimer;
  Timer? _glanceTimer;
  double _side = 1;
  bool _on = false;
  bool _fresh = true;

  /// One pass of the idle loop: quicker when excited, slower when drowsy.
  static Duration _period(MascotMood mood) => switch (mood) {
    MascotMood.cheer || MascotMood.celebrate => const Duration(milliseconds: 1800),
    MascotMood.sleepy => const Duration(milliseconds: 3600),
    MascotMood.sad => const Duration(milliseconds: 3200),
    _ => const Duration(milliseconds: 2400),
  };

  /// A glance eases out to the side, holds, and eases back.
  static double _glanceCurve(double t) {
    if (t <= 0 || t >= 1) return 0;
    if (t < 0.25) return Curves.easeOutCubic.transform(t / 0.25);
    if (t > 0.75) return Curves.easeOutCubic.transform((1 - t) / 0.25);
    return 1;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTickers();
  }

  @override
  void didUpdateWidget(Mascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTickers();
    if (oldWidget.mood != widget.mood && _on) {
      _mood!.forward(from: 0);
      _loop!.repeat(period: _period(widget.mood));
    }
  }

  void _syncTickers() {
    final on = widget.animate && context.motion.decor;
    // A lantern that arrives alive lights up; one that wakes later (a reaction) is already lit.
    final ignite = on && _fresh;
    _fresh = false;
    if (on == _on) return;
    _on = on;
    if (on) {
      _loop ??= AnimationController(vsync: this);
      _blink ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 160));
      _glance ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
      _mood ??= AnimationController(vsync: this, duration: Motion.bouncy, value: 1);
      _light ??= AnimationController(vsync: this, duration: Motion.celebrate, value: 1);
      _loop!.repeat(period: _period(widget.mood));
      if (ignite) _light!.forward(from: 0);
      _scheduleBlink();
      _scheduleGlance();
    } else {
      _loop?.stop();
      _blink?.stop();
      _glance?.stop();
      _glance?.value = 0;
      _mood?.stop();
      _mood?.value = 1;
      _light?.stop();
      _light?.value = 1;
      _blinkTimer?.cancel();
      _blinkTimer = null;
      _glanceTimer?.cancel();
      _glanceTimer = null;
    }
  }

  void _scheduleBlink({bool again = false}) {
    _blinkTimer?.cancel();
    final wait = again ? 220 : 2500 + _rnd.nextInt(3000);
    _blinkTimer = Timer(Duration(milliseconds: wait), () {
      if (!mounted || !_on) return;
      _blink!.forward().then((_) => _blink!.reverse()).then((_) {
        // Now and then the blink doubles, as real ones do.
        if (mounted && _on) _scheduleBlink(again: !again && _rnd.nextInt(4) == 0);
      });
    });
  }

  void _scheduleGlance() {
    _glanceTimer?.cancel();
    _glanceTimer = Timer(Duration(milliseconds: 3000 + _rnd.nextInt(4000)), () {
      if (!mounted || !_on) return;
      _side = _rnd.nextBool() ? 1 : -1;
      _glance!.forward(from: 0).then((_) {
        if (mounted && _on) _scheduleGlance();
      });
    });
  }

  @override
  void dispose() {
    _blinkTimer?.cancel();
    _glanceTimer?.cancel();
    _loop?.dispose();
    _blink?.dispose();
    _glance?.dispose();
    _mood?.dispose();
    _light?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final palette = (
      brass: c.coin,
      brassDark: c.coinShade,
      glass: c.surfaceRaised,
      flame: c.flameStart,
      flameHot: c.flameMid,
      ember: c.lilac,
      face: c.textPrimary,
      glow: c.coin,
      coral: c.coral,
      lagoon: c.lagoon,
      correct: c.correct,
      onCoral: c.onCoral,
    );
    Widget paint({
      double phase = 0,
      double blink = 0,
      double look = 0,
      double moodT = 1,
      double lit = 1,
      bool live = false,
    }) => CustomPaint(
      painter: _MascotPainter(
        mood: widget.mood,
        costume: widget.costume,
        phase: phase,
        blink: blink,
        look: look,
        moodT: moodT,
        lit: lit,
        live: live,
        palette: palette,
      ),
    );
    final child = _on
        ? AnimatedBuilder(
            animation: Listenable.merge([_loop, _blink, _glance, _mood, _light]),
            builder: (context, _) => paint(
              phase: _loop!.value,
              blink: _blink!.value,
              look: _side * _glanceCurve(_glance!.value),
              moodT: Curves.easeOutBack.transform(_mood!.value),
              lit: Motion.overshoot.transform(_light!.value),
              live: true,
            ),
          )
        : paint();
    // Centered so a stretching parent (dialog content, a stretched Column) can't distort the
    // drawing; with loose constraints this sizes to the mascot itself.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: RepaintBoundary(
        child: SizedBox(width: widget.size, height: widget.size * 1.25, child: child),
      ),
    );
  }
}

class _MascotPainter extends CustomPainter {
  _MascotPainter({
    required this.mood,
    required this.costume,
    required this.phase,
    required this.blink,
    required this.look,
    required this.moodT,
    required this.lit,
    required this.live,
    required this.palette,
  });

  final MascotMood mood;
  final MascotCostume costume;

  /// Where the idle loop is, 0..1; everything periodic hangs off it so the loop closes
  /// without a seam.
  final double phase;
  final double blink;

  /// Where the eyes look, -1 (left) .. 1 (right).
  final double look;
  final double moodT;

  /// How far the flame has caught, 0..1: the entrance, when the lantern lights up.
  final double lit;

  /// False for a static frame: no dance, no sway, no embers.
  final bool live;
  final MascotPalette palette;

  static const _ink = Color(0xFF2A1A00);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final wave = math.sin(phase * math.pi * 2);
    final hop = mood == MascotMood.cheer || mood == MascotMood.celebrate;
    final energy = switch (mood) {
      MascotMood.cheer => 1.8,
      MascotMood.celebrate => 1.6,
      MascotMood.wow => 1.4,
      MascotMood.happy => 1.2,
      MascotMood.oops => 0.9,
      MascotMood.sad => 0.6,
      MascotMood.sleepy => 0.5,
      MascotMood.idle || MascotMood.thinking || MascotMood.wave => 1.0,
    };
    // The flame's dance is three harmonics summed, each a whole number of cycles per loop.
    final f1 = live ? math.sin(phase * math.pi * 6) : 0.0;
    final f2 = live ? math.sin(phase * math.pi * 10 + 1.3) : 0.0;
    final f3 = live ? math.sin(phase * math.pi * 16 + 2.1) : 0.0;

    if (live) {
      // Float (a hop when excited), a sway from the hook, squash on landing.
      final dy = hop
          ? -wave.abs() * h * 0.03
          : wave * h * (mood == MascotMood.sleepy ? 0.008 : 0.015);
      canvas.translate(0, dy);
      final swing = switch (mood) {
        MascotMood.cheer || MascotMood.celebrate => 0.045,
        MascotMood.happy || MascotMood.wave => 0.03,
        MascotMood.sad || MascotMood.sleepy => 0.015,
        _ => 0.025,
      };
      final pivot = Offset(cx, h * 0.02);
      canvas
        ..translate(pivot.dx, pivot.dy)
        ..rotate(math.sin(phase * math.pi * 2 + 0.9) * swing)
        ..translate(-pivot.dx, -pivot.dy);
      if (hop) {
        final squash = (1 - wave.abs()) * 0.04 - wave.abs() * 0.015;
        final foot = Offset(cx, h * 0.9);
        canvas
          ..translate(foot.dx, foot.dy)
          ..scale(1 + squash, 1 - squash)
          ..translate(-foot.dx, -foot.dy);
      }
    }
    final bodyRect = Rect.fromLTWH(w * 0.14, h * 0.2, w * 0.72, h * 0.6);
    final flameCenter = Offset(cx, h * 0.52);
    final flameColor = mood == MascotMood.sad ? palette.ember : palette.flame;
    final coreColor = mood == MascotMood.sad ? palette.ember : palette.flameHot;

    // Halo, breathing with the float.
    final intensity = switch (mood) {
      MascotMood.celebrate || MascotMood.cheer => 1.0,
      MascotMood.wow => 0.9,
      MascotMood.happy => 0.8,
      MascotMood.wave => 0.7,
      MascotMood.idle => 0.55,
      MascotMood.thinking => 0.45,
      MascotMood.oops => 0.3,
      MascotMood.sleepy => 0.25,
      MascotMood.sad => 0.2,
    };
    final breath = (live ? 0.9 + 0.1 * wave : 1.0) * lit.clamp(0.0, 1.0);
    canvas.drawCircle(
      Offset(cx, h * 0.5),
      w * (0.42 + 0.12 * intensity * moodT) * (live ? 1 + 0.03 * wave : 1),
      Paint()
        ..color = palette.glow.withValues(alpha: 0.18 * intensity * breath)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );

    // Hook and cap.
    final brassPaint = Paint()..color = palette.brass;
    final darkPaint = Paint()..color = palette.brassDark;
    canvas.drawArc(
      Rect.fromCircle(center: Offset(cx, h * 0.1), radius: w * 0.09),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = palette.brassDark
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

    // Glass body, lit from inside by the flame.
    final glassRRect = RRect.fromRectAndRadius(bodyRect, Radius.circular(w * 0.2));
    canvas.drawRRect(glassRRect, Paint()..color = palette.glass);
    final glow = intensity * (live ? 0.85 + 0.15 * f1 : 1) * lit.clamp(0.0, 1.0);
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            flameColor.withValues(alpha: 0.5 * glow),
            flameColor.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: flameCenter, radius: w * 0.5)),
    );
    canvas.drawRRect(
      glassRRect,
      Paint()
        ..color = palette.brass
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.03,
    );
    // Side bars.
    for (final x in [w * 0.32, w * 0.68]) {
      canvas.drawLine(
        Offset(x, h * 0.22),
        Offset(x, h * 0.78),
        Paint()
          ..color = palette.brass.withValues(alpha: 0.35)
          ..strokeWidth = w * 0.015,
      );
    }

    // Flame (the face lives in it). The tip licks and leans; the body breathes when asleep.
    final flameScale = switch (mood) {
      MascotMood.celebrate || MascotMood.cheer => 1.25,
      MascotMood.wow => 1.2,
      MascotMood.happy => 1.1,
      MascotMood.wave => 1.05,
      MascotMood.oops => 0.85,
      MascotMood.sad => 0.8,
      MascotMood.sleepy => 0.7,
      MascotMood.idle || MascotMood.thinking => 1.0,
    };
    final breathe = live && mood == MascotMood.sleepy ? 1 + 0.04 * wave : 1.0;
    final s = (0.85 + 0.15 * moodT) * flameScale * breathe * (0.15 + 0.85 * lit) * w * 0.2;
    final lick = 1 + (0.05 * f1 + 0.035 * f2 + 0.02 * f3) * energy;
    final lean = (0.12 * f2 + 0.06 * f3) * energy * s;
    final girth = 1 + (0.03 * f1 - 0.02 * f3) * energy;
    final tip = Offset(flameCenter.dx + lean, flameCenter.dy - s * 1.5 * lick);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..quadraticBezierTo(
        flameCenter.dx + s * 1.1 * girth,
        flameCenter.dy - s * 0.3,
        flameCenter.dx,
        flameCenter.dy + s,
      )
      ..quadraticBezierTo(
        flameCenter.dx - s * 1.1 * girth,
        flameCenter.dy - s * 0.3,
        tip.dx,
        tip.dy,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = flameColor.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(flameColor, coreColor, 0.4)!, flameColor],
          stops: const [0, 0.55],
        ).createShader(path.getBounds()),
    );
    final coreTip = Offset(flameCenter.dx + lean * 0.5, flameCenter.dy - s * 0.7 * lick);
    final inner = Path()
      ..moveTo(coreTip.dx, coreTip.dy)
      ..quadraticBezierTo(
        flameCenter.dx + s * 0.55,
        flameCenter.dy,
        flameCenter.dx,
        flameCenter.dy + s * 0.75,
      )
      ..quadraticBezierTo(flameCenter.dx - s * 0.55, flameCenter.dy, coreTip.dx, coreTip.dy)
      ..close();
    canvas.drawPath(inner, Paint()..color = coreColor.withValues(alpha: 0.9));

    // Embers rising off the tip, kept inside the glass.
    if (live && energy >= 1) {
      canvas
        ..save()
        ..clipRRect(glassRRect);
      final ember = Paint();
      for (var i = 0; i < 3; i++) {
        final t = (phase + i / 3) % 1;
        final p = Offset(
          flameCenter.dx + lean * 0.3 + math.sin(t * math.pi * 4 + i * 2.1) * s * 0.3,
          flameCenter.dy - s * 1.3 - s * 0.9 * t,
        );
        ember.color = flameColor.withValues(alpha: (1 - t) * (1 - t) * 0.9);
        canvas.drawCircle(p, s * 0.09 * (1 - 0.5 * t), ember);
      }
      canvas.restore();
    }

    // Eyes. A thinking Nour looks up; a glance drifts the pupils to one side.
    final eyeY = flameCenter.dy - s * 0.05;
    final eyeDx = s * 0.32;
    final gaze = Offset(look * s * 0.06, mood == MascotMood.thinking ? -s * 0.05 : 0);
    final pupilY = eyeY + gaze.dy;
    final eyePaint = Paint()..color = _ink;
    final arcPaint = Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.08
      ..strokeCap = StrokeCap.round;
    for (final sign in [-1, 1]) {
      final ex = flameCenter.dx + sign * eyeDx + gaze.dx;
      final happyArc = switch (mood) {
        MascotMood.happy || MascotMood.celebrate || MascotMood.cheer => true,
        MascotMood.wave => sign == 1,
        _ => false,
      };
      if (happyArc) {
        canvas.drawArc(
          Rect.fromCenter(center: Offset(ex, pupilY), width: s * 0.3, height: s * 0.3),
          math.pi,
          math.pi,
          false,
          arcPaint,
        );
      } else if (mood == MascotMood.wow) {
        final open = 1 - blink;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(ex, pupilY), width: s * 0.24, height: s * 0.3 * open),
          eyePaint,
        );
        if (open > 0.5) {
          canvas.drawCircle(
            Offset(ex - s * 0.05, pupilY - s * 0.08),
            s * 0.05,
            Paint()..color = palette.glass,
          );
        }
      } else {
        var eyeH = s * 0.22 * (1 - blink) * (mood == MascotMood.sleepy ? 0.5 : 1);
        if (mood == MascotMood.oops) eyeH *= 0.8;
        canvas.drawOval(
          Rect.fromCenter(center: Offset(ex, pupilY), width: s * 0.16, height: math.max(eyeH, 0.5)),
          eyePaint,
        );
        if (mood == MascotMood.sleepy) {
          // Heavy lids.
          canvas.drawLine(
            Offset(ex - s * 0.11, pupilY - eyeH / 2),
            Offset(ex + s * 0.11, pupilY - eyeH / 2),
            arcPaint..strokeWidth = s * 0.06,
          );
          arcPaint.strokeWidth = s * 0.08;
        }
      }
      if (mood == MascotMood.oops) {
        // Worried brows: the inner ends sit higher.
        canvas.drawLine(
          Offset(ex - sign * s * 0.12, pupilY - s * 0.2),
          Offset(ex + sign * s * 0.08, pupilY - s * 0.27),
          arcPaint..strokeWidth = s * 0.06,
        );
        arcPaint.strokeWidth = s * 0.08;
      }
    }

    // Mouth.
    final mouthY = flameCenter.dy + s * 0.32;
    final mouthPaint = Paint()
      ..color = _ink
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
      case MascotMood.cheer:
        final rect = Rect.fromCenter(
          center: Offset(cx, mouthY - s * 0.05),
          width: s * 0.6,
          height: s * 0.4,
        );
        canvas
          ..drawArc(rect, 0, math.pi, false, Paint()..color = palette.flameHot)
          ..drawArc(rect, 0, math.pi, false, mouthPaint);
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
      case MascotMood.wow:
        canvas.drawOval(
          Rect.fromCenter(center: Offset(cx, mouthY + s * 0.05), width: s * 0.22, height: s * 0.3),
          eyePaint,
        );
      case MascotMood.oops:
        final zig = Path()..moveTo(cx - s * 0.2, mouthY + s * 0.05);
        for (var i = 1; i <= 3; i++) {
          zig.lineTo(cx - s * 0.2 + s * 0.4 * i / 3, mouthY + (i.isOdd ? -s * 0.05 : s * 0.05));
        }
        canvas.drawPath(zig, mouthPaint);
      case MascotMood.idle:
      case MascotMood.wave:
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, mouthY - s * 0.02), width: s * 0.3, height: s * 0.18),
          0,
          math.pi,
          false,
          mouthPaint,
        );
    }

    // Mood extras: arms, surprise ticks, the sweat drop.
    final armPaint = Paint()
      ..color = palette.brassDark
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035
      ..strokeCap = StrokeCap.round;
    switch (mood) {
      case MascotMood.wave:
        final shoulder = Offset(w * 0.86, h * 0.5);
        final reach = Offset(w * 0.12, -h * 0.18);
        final angle = math.atan2(reach.dy, reach.dx) + math.sin(phase * math.pi * 4) * 0.35;
        final hand = shoulder + Offset(math.cos(angle), math.sin(angle)) * reach.distance;
        canvas
          ..drawLine(shoulder, hand, armPaint)
          ..drawCircle(hand, w * 0.03, brassPaint);
      case MascotMood.cheer:
        for (final sign in [-1, 1]) {
          final shoulder = Offset(cx + sign * w * 0.36, h * 0.5);
          final hand = Offset(cx + sign * w * 0.48, h * 0.3);
          canvas
            ..drawLine(shoulder, hand, armPaint)
            ..drawCircle(hand, w * 0.03, brassPaint);
        }
      case MascotMood.wow:
        final tick = Paint()
          ..color = palette.flame.withValues(alpha: (0.9 * moodT).clamp(0, 1))
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.02
          ..strokeCap = StrokeCap.round;
        for (final deg in [-60, -90, -120]) {
          final a = deg * math.pi / 180;
          final dir = Offset(math.cos(a), math.sin(a));
          canvas.drawLine(flameCenter + dir * (w * 0.36), flameCenter + dir * (w * 0.44), tick);
        }
      case MascotMood.oops:
        final x = cx + s * 0.55;
        final y = eyeY - s * 0.15;
        final sz = s * 0.14;
        final drop = Path()
          ..moveTo(x, y - sz)
          ..quadraticBezierTo(x + sz * 0.8, y + sz * 0.3, x, y + sz * 0.6)
          ..quadraticBezierTo(x - sz * 0.8, y + sz * 0.3, x, y - sz)
          ..close();
        canvas.drawPath(drop, Paint()..color = palette.lagoon);
      default:
        break;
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

    _paintCostume(canvas, w, h, cx, flameCenter, s, eyeY, eyeDx);

    // Asleep: three z's drift up from the cap.
    if (live && mood == MascotMood.sleepy) {
      final z = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.02
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      for (var i = 0; i < 3; i++) {
        final t = (phase + i / 3) % 1;
        final k = w * (0.04 + 0.05 * t);
        final o = Offset(
          w * 0.66 + w * 0.2 * t + math.sin(t * math.pi * 2) * w * 0.03,
          h * 0.2 - h * 0.18 * t,
        );
        z.color = palette.face.withValues(alpha: math.sin(t * math.pi) * 0.8);
        canvas.drawPath(
          Path()
            ..moveTo(o.dx - k / 2, o.dy - k / 2)
            ..lineTo(o.dx + k / 2, o.dy - k / 2)
            ..lineTo(o.dx - k / 2, o.dy + k / 2)
            ..lineTo(o.dx + k / 2, o.dy + k / 2),
          z,
        );
      }
    }

    // Celebration sparkles.
    if (mood == MascotMood.celebrate || mood == MascotMood.cheer) {
      final sp = Paint()..color = palette.flame.withValues(alpha: (0.9 * moodT * lit).clamp(0, 1));
      for (var i = 0; i < 6; i++) {
        final a = i * math.pi / 3 + phase * math.pi * 2;
        final r = w * (0.5 + 0.06 * math.sin(phase * math.pi * 4 + i));
        final p = Offset(cx + math.cos(a) * r, h * 0.5 + math.sin(a) * r * 0.8);
        _star(canvas, p, w * 0.03, sp);
      }
    }
  }

  void _paintCostume(
    Canvas canvas,
    double w,
    double h,
    double cx,
    Offset flameCenter,
    double s,
    double eyeY,
    double eyeDx,
  ) {
    final face = Paint()..color = palette.face;
    switch (costume) {
      case MascotCostume.none:
        return;
      case MascotCostume.speed:
        final ring = Paint()
          ..color = palette.brassDark
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.07;
        for (final sign in [-1, 1]) {
          canvas.drawCircle(Offset(cx + sign * eyeDx, eyeY), s * 0.3, ring);
        }
        canvas
          ..drawLine(Offset(cx - eyeDx + s * 0.3, eyeY), Offset(cx + eyeDx - s * 0.3, eyeY), ring)
          ..drawLine(Offset(cx - eyeDx - s * 0.3, eyeY), Offset(w * 0.16, eyeY), ring);
        final line = Paint()
          ..color = palette.flame.withValues(alpha: 0.7)
          ..strokeWidth = w * 0.02
          ..strokeCap = StrokeCap.round;
        final reach = w * 0.1 - math.sin(phase * math.pi * 2) * w * 0.03;
        for (final y in [h * 0.42, h * 0.52, h * 0.62]) {
          canvas.drawLine(Offset(0, y), Offset(reach, y), line);
        }
      case MascotCostume.minefield:
        final olive = Paint()
          ..color = Color.alphaBlend(palette.face.withValues(alpha: 0.35), palette.correct);
        canvas
          ..drawArc(Rect.fromLTWH(w * 0.2, 0, w * 0.6, h * 0.3), math.pi, math.pi, true, olive)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.16, h * 0.14, w * 0.68, h * 0.035),
              Radius.circular(w * 0.02),
            ),
            olive,
          );
      case MascotCostume.wager:
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.32, 0, w * 0.36, h * 0.16),
              Radius.circular(w * 0.03),
            ),
            face,
          )
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(w * 0.24, h * 0.13, w * 0.52, h * 0.03),
              Radius.circular(w * 0.015),
            ),
            face,
          )
          ..drawRect(
            Rect.fromLTWH(w * 0.32, h * 0.1, w * 0.36, h * 0.025),
            Paint()..color = palette.brass,
          );
        final side = w * 0.12;
        canvas
          ..save()
          ..translate(w * 0.86, h * 0.64)
          ..rotate(0.26);
        final die = RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: side, height: side),
          Radius.circular(w * 0.02),
        );
        canvas
          ..drawRRect(die, Paint()..color = palette.glass)
          ..drawRRect(
            die,
            Paint()
              ..color = palette.face
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.012,
          );
        for (final p in [
          Offset(-side * 0.25, -side * 0.25),
          Offset.zero,
          Offset(side * 0.25, side * 0.25),
        ]) {
          canvas.drawCircle(p, w * 0.012, face);
        }
        canvas.restore();
      case MascotCostume.suddenDeath:
        final skull = Rect.fromLTWH(w * 0.4, h * 0.11, w * 0.2, h * 0.1);
        canvas
          ..drawOval(skull, Paint()..color = palette.glass)
          ..drawOval(
            skull,
            Paint()
              ..color = palette.face
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.012,
          );
        for (final sign in [-1, 1]) {
          canvas.drawCircle(Offset(cx + sign * w * 0.045, h * 0.15), w * 0.025, face);
        }
        final nose = Path()
          ..moveTo(cx, h * 0.17)
          ..lineTo(cx - w * 0.015, h * 0.19)
          ..lineTo(cx + w * 0.015, h * 0.19)
          ..close();
        canvas.drawPath(nose, face);
        final tooth = Paint()
          ..color = palette.face
          ..strokeWidth = w * 0.01;
        for (final sign in [-1, 1]) {
          canvas.drawLine(
            Offset(cx + sign * w * 0.02, h * 0.195),
            Offset(cx + sign * w * 0.02, h * 0.21),
            tooth,
          );
        }
      case MascotCostume.bingo:
        final hat = Path()
          ..moveTo(cx, 0)
          ..lineTo(w * 0.36, h * 0.17)
          ..lineTo(w * 0.64, h * 0.17)
          ..close();
        canvas
          ..drawPath(hat, Paint()..color = palette.ember)
          ..save()
          ..clipPath(hat);
        final stripe = Paint()
          ..color = palette.coral
          ..strokeWidth = h * 0.02;
        canvas
          ..drawLine(Offset(w * 0.3, h * 0.06), Offset(w * 0.7, h * 0.12), stripe)
          ..drawLine(Offset(w * 0.3, h * 0.12), Offset(w * 0.7, h * 0.18), stripe)
          ..restore()
          ..drawCircle(Offset(cx, w * 0.02), w * 0.035, Paint()..color = palette.flame);
      case MascotCostume.live:
        final r = w * 0.11;
        final b = Offset(w * 0.86, h * 0.26);
        canvas
          ..drawCircle(b, r, Paint()..color = palette.coral)
          ..drawCircle(
            b,
            r,
            Paint()
              ..color = palette.glass
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.02,
          );
        final k = r * 0.9;
        final five = Path()
          ..moveTo(b.dx + 0.3 * k, b.dy - 0.5 * k)
          ..lineTo(b.dx - 0.3 * k, b.dy - 0.5 * k)
          ..lineTo(b.dx - 0.33 * k, b.dy - 0.05 * k)
          ..quadraticBezierTo(b.dx + 0.55 * k, b.dy - 0.15 * k, b.dx + 0.3 * k, b.dy + 0.3 * k)
          ..quadraticBezierTo(b.dx + 0.05 * k, b.dy + 0.6 * k, b.dx - 0.35 * k, b.dy + 0.38 * k);
        canvas.drawPath(
          five,
          Paint()
            ..color = palette.onCoral
            ..style = PaintingStyle.stroke
            ..strokeWidth = r * 0.22
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round,
        );
      case MascotCostume.showdown:
        final pin = Offset(w * 0.74, h * 0.68);
        canvas
          ..drawCircle(pin, w * 0.1, Paint()..color = palette.glass)
          ..drawCircle(
            pin,
            w * 0.1,
            Paint()
              ..color = palette.brass
              ..style = PaintingStyle.stroke
              ..strokeWidth = w * 0.015,
          );
        final blade = Paint()
          ..color = palette.brassDark
          ..strokeWidth = w * 0.018
          ..strokeCap = StrokeCap.round;
        final hilt = Paint()
          ..color = palette.coral
          ..strokeWidth = w * 0.018
          ..strokeCap = StrokeCap.round;
        for (final sign in [-1, 1]) {
          final dir = Offset(sign * math.cos(math.pi / 4), -math.sin(math.pi / 4));
          final tip = pin + dir * (w * 0.08);
          final butt = pin - dir * (w * 0.08);
          final across = Offset(-dir.dy, dir.dx) * (w * 0.02);
          canvas
            ..drawLine(butt, tip, blade)
            ..drawLine(butt + across, butt - across, hilt);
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
      old.costume != costume ||
      old.phase != phase ||
      old.blink != blink ||
      old.look != look ||
      old.moodT != moodT ||
      old.lit != lit ||
      old.live != live ||
      old.palette != palette;
}
