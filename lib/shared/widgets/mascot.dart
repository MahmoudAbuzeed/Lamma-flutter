import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Nour's moods. Each is one cat animation under assets/lottie/cat/ (fetched by
/// `tool/mascot/fetch_cats.py`); a mood the set has no animation for borrows the nearest one.
enum MascotMood {
  idle('idle'),
  happy('happy'),
  sad('sad'),
  thinking('thinking'),
  celebrate('celebrate'),
  sleepy('sleepy'),
  wave('happy'),
  wow('wow'),
  oops('oops'),
  cheer('cheer');

  const MascotMood(this._file);

  final String _file;

  String get asset => 'assets/lottie/cat/$_file.json';

  /// The moods that pop hearts in a look with [LammaFeel.mascotCharm].
  bool get glad => switch (this) {
    happy || celebrate || cheer || wave || wow => true,
    _ => false,
  };
}

/// "Nour" (نور), the orange cat. Alive, the mood's animation loops and a mood change cross-fades;
/// with [animate] false (or reduced motion) the cat holds its first frame and owns no ticker,
/// so dozens of static copies on one screen cost nothing per frame. In a look with
/// [LammaFeel.mascotCharm] she sits in a soft glow, and a glad mood pops a few hearts once.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.mood = MascotMood.idle, this.size = 120, this.animate = true});

  /// Parses every mood off the UI thread into Lottie's shared cache. A mood
  /// met for the first time is otherwise parsed on the UI thread in the frame
  /// it appears (a right answer, a host line), with a blank frame before it.
  static Future<void> precacheAll() async {
    final assets = {for (final m in MascotMood.values) m.asset};
    await Future.wait([
      for (final a in assets)
        AssetLottie(a, backgroundLoading: true).load().then((_) {}, onError: (_) {}),
    ]);
  }

  final MascotMood mood;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final live = animate && context.motion.decor;
    final charm = context.feel.mascotCharm;
    final height = size * 1.25;
    final Widget cat = Lottie.asset(
      mood.asset,
      key: ValueKey(mood.asset),
      animate: live,
      width: size,
      height: height,
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => const SizedBox.shrink(),
    );
    final switcher = live ? AnimatedSwitcher(duration: Motion.base, child: cat) : cat;
    // Centered so a stretching parent (dialog content, a stretched Column) can't distort the
    // drawing; with loose constraints this sizes to the mascot itself.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: height,
          child: charm
              ? Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: _Glow(color: context.colors.saffron)),
                    Positioned.fill(child: switcher),
                    if (live && mood.glad)
                      Positioned.fill(
                        child: _HeartPop(key: ValueKey(mood), size: size),
                      ),
                  ],
                )
              : switcher,
        ),
      ),
    );
  }
}

/// A still pool of light behind the cat.
class _Glow extends StatelessWidget {
  const _Glow({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        center: const Alignment(0, 0.1),
        radius: 0.6,
        colors: [color.withValues(alpha: 0.22), color.withValues(alpha: 0)],
      ),
    ),
  );
}

/// Hearts and twinkles that rise from around the cat's head once, then are gone.
class _HeartPop extends StatefulWidget {
  const _HeartPop({required this.size, super.key});

  final double size;

  @override
  State<_HeartPop> createState() => _HeartPopState();
}

class _HeartPopState extends State<_HeartPop> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..forward();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: CustomPaint(painter: _PopPainter(_ctrl, [c.saffron, c.lilac, c.coral, c.saffron])),
    );
  }
}

class _PopPainter extends CustomPainter {
  _PopPainter(this.t, this.colors) : super(repaint: t);

  final Animation<double> t;
  final List<Color> colors;

  /// Start (x as a fraction of the width), drift and delay of each piece.
  static const _pieces = [
    (0.18, -0.10, 0.0),
    (0.82, 0.08, 0.12),
    (0.32, 0.06, 0.28),
    (0.7, -0.06, 0.4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (t.isCompleted) return;
    final paint = Paint();
    final unit = size.width;
    for (final (i, (x, drift, delay)) in _pieces.indexed) {
      final local = ((t.value - delay) / (1 - delay)).clamp(0.0, 1.0);
      if (local == 0) continue;
      final rise = Curves.easeOutCubic.transform(local);
      final grow = local < 0.25 ? Curves.easeOutBack.transform(local / 0.25) : 1.0;
      paint.color = colors[i % colors.length].withValues(alpha: 1 - local);
      final at = Offset((x + drift * rise) * unit, size.height * (0.32 - 0.3 * rise));
      CuteShapes.draw(
        canvas,
        i.isEven ? CuteShapes.heart : CuteShapes.twinkle,
        at,
        unit * 0.13 * grow,
        i.isEven ? math.sin(local * math.pi) * 0.25 : local * 1.5,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PopPainter old) => old.colors != colors;
}
