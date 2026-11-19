import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';

/// 3, 2, 1, then the go line: each value lands with a scale-down pop.
class CountdownBig extends StatelessWidget {
  const CountdownBig({
    required this.value,
    required this.goLabel,
    super.key,
    this.accent,
    this.color,
  });

  /// 3, 2, 1 count down; 0 shows [goLabel].
  final int value;
  final String goLabel;

  /// Colour of the go line.
  final Color? accent;

  /// Colour of the digits, for a countdown drawn on a glass pane.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final go = value <= 0;
    final child = Text(
      go ? goLabel : '$value',
      key: ValueKey(value),
      style: go
          ? LammaType.displayMd.copyWith(color: accent ?? c.saffronText)
          : LammaType.numberScore.copyWith(fontSize: 64, color: color ?? c.textPrimary),
      textDirection: go ? null : TextDirection.ltr,
    );
    if (!context.motion.structure) return child;
    return child
        .animate(key: ValueKey(value))
        .fadeIn(duration: Motion.fast)
        .scale(
          begin: const Offset(1.6, 1.6),
          end: const Offset(1, 1),
          duration: Motion.bouncy,
          curve: Motion.emphasized,
        );
  }
}
