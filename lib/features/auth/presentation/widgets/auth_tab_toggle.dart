import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';

/// Two tabs in a pill, the selected one under a sliding teal thumb that overshoots a little.
class AuthTabToggle extends StatelessWidget {
  const AuthTabToggle({
    required this.labels,
    required this.index,
    required this.onChanged,
    super.key,
  });

  final (String, String) labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const radius = LammaRadius.pill;
    final motion = context.motion;
    final slide = motion.decor ? Motion.bouncy : (motion.structure ? Motion.fast : Duration.zero);
    const height = 50.0;
    const inset = 4.0;
    return Container(
      height: height,
      padding: const EdgeInsets.all(inset),
      decoration: BoxDecoration(
        color: c.canvas,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: c.hairline),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: index == 0
                ? AlignmentDirectional.centerStart
                : AlignmentDirectional.centerEnd,
            duration: slide,
            curve: Motion.overshoot,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: c.saffron,
                  borderRadius: BorderRadius.circular(radius),
                  boxShadow: [
                    BoxShadow(
                      color: c.saffronDeep.withValues(alpha: 0.35),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (i, label) in [labels.$1, labels.$2].indexed)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == index,
                    child: Squishy(
                      onTap: i == index ? null : () => onChanged(i),
                      pressedScale: 0.94,
                      child: Center(
                        child: AnimatedDefaultTextStyle(
                          duration: motion.structure ? Motion.base : Duration.zero,
                          style: LammaType.titleMd.copyWith(
                            color: i == index ? c.onSaffron : c.textSecondary,
                            height: 1.2,
                          ),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
