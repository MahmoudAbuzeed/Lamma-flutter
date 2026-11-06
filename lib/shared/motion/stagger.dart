import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'motion_scale.dart';
import 'motion_tokens.dart';

/// One-shot entrance for list and rail items: fade + a short slide, staggered
/// by index. Played once per key; reduced motion keeps only the fade.
class StaggerIn extends StatelessWidget {
  const StaggerIn({
    required this.index,
    required this.child,
    super.key,
    this.step = Motion.staggerItem,
    this.slide = 0.08,
    this.horizontal = false,
  });

  final int index;
  final Widget child;
  final Duration step;
  final double slide;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final scale = context.motion;
    if (scale == MotionScale.off) return child;
    final delay = scale == MotionScale.full ? Motion.stagger(index, step: step) : Duration.zero;
    var a = child.animate(delay: delay).fadeIn(duration: Motion.base, curve: Motion.standard);
    if (scale == MotionScale.full) {
      a = horizontal
          ? a.slideX(begin: slide, end: 0, duration: Motion.base, curve: Motion.emphasized)
          : a.slideY(begin: slide, end: 0, duration: Motion.base, curve: Motion.emphasized);
    }
    return a;
  }
}

/// Scale-pop used when a value lands (score, badge, crown).
class PopIn extends StatelessWidget {
  const PopIn({required this.child, super.key, this.delay = Duration.zero});

  final Widget child;
  final Duration delay;

  @override
  Widget build(BuildContext context) {
    if (!context.motion.structure) return child;
    return child
        .animate(delay: delay)
        .fadeIn(duration: Motion.fast)
        .scale(
          begin: const Offset(0.7, 0.7),
          end: const Offset(1, 1),
          duration: Motion.bouncy,
          curve: Motion.overshoot,
        );
  }
}
