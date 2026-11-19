import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// A rounded progress bar that fills from the reading-start edge.
class LammaProgressBar extends StatelessWidget {
  const LammaProgressBar({
    required this.value,
    super.key,
    this.color,
    this.trackColor,
    this.height = 8,
  });

  /// 0..1.
  final double value;
  final Color? color;
  final Color? trackColor;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final target = value.clamp(0.0, 1.0);
    Widget fill(double v) => ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: SizedBox(
        height: height,
        child: ColoredBox(
          color: trackColor ?? c.outline,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: v,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color ?? c.saffron,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      value: '${(target * 100).round()}%',
      child: context.motion.structure
          ? TweenAnimationBuilder<double>(
              tween: Tween(end: target),
              duration: Motion.enter,
              curve: Motion.standard,
              builder: (_, v, _) => fill(v),
            )
          : fill(target),
    );
  }
}
