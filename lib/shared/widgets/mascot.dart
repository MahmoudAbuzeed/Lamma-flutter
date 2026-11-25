import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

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
}

/// "Nour" (نور), the orange cat. Alive, the mood's animation loops and a mood change cross-fades;
/// with [animate] false (or reduced motion) the cat holds its first frame and owns no ticker,
/// so dozens of static copies on one screen cost nothing per frame.
class Mascot extends StatelessWidget {
  const Mascot({super.key, this.mood = MascotMood.idle, this.size = 120, this.animate = true});

  final MascotMood mood;
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final live = animate && context.motion.decor;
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
    // Centered so a stretching parent (dialog content, a stretched Column) can't distort the
    // drawing; with loose constraints this sizes to the mascot itself.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: RepaintBoundary(
        child: SizedBox(
          width: size,
          height: height,
          child: live ? AnimatedSwitcher(duration: Motion.base, child: cat) : cat,
        ),
      ),
    );
  }
}
