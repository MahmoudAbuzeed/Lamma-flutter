import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'flip_card.dart';
import 'motion_scale.dart';
import 'motion_tokens.dart';

/// [AnimatedSwitcher] with a page turn: the old child turns away to 90°, then the new one
/// turns in from −90°. Only one child paints at any moment. A child with the same key is
/// updated in place.
///
/// [flip] false, or reduced motion, cross-fades instead; [MotionScale.off] swaps at once.
class FlipSwitcher extends StatefulWidget {
  const FlipSwitcher({
    required this.child,
    super.key,
    this.duration = Motion.enter,
    this.axis = FlipAxis.horizontal,
    this.flip = true,
    this.perspective = 0.001,
  });

  final Widget child;
  final Duration duration;
  final FlipAxis axis;
  final bool flip;
  final double perspective;

  @override
  State<FlipSwitcher> createState() => _FlipSwitcherState();
}

class _FlipSwitcherState extends State<FlipSwitcher> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late Widget _current = widget.child;
  Widget? _outgoing;

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) setState(() => _outgoing = null);
    });
  }

  @override
  void didUpdateWidget(FlipSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) _ctrl.duration = widget.duration;
    if (Widget.canUpdate(_current, widget.child)) {
      _current = widget.child;
      return;
    }
    if (!context.motion.structure) {
      _current = widget.child;
      _outgoing = null;
      return;
    }
    _outgoing = _current;
    _current = widget.child;
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outgoing = _outgoing;
    if (outgoing == null) return _current;
    final turn = widget.flip && context.motion == MotionScale.full;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final sign = widget.axis == FlipAxis.horizontal && rtl ? -1.0 : 1.0;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        final firstHalf = t < 0.5;
        final Widget shown;
        if (!turn) {
          shown = Stack(
            alignment: Alignment.center,
            children: [
              Opacity(opacity: 1 - Motion.standard.transform(t), child: outgoing),
              Opacity(opacity: Motion.standard.transform(t), child: _current),
            ],
          );
        } else {
          final angle = firstHalf
              ? Motion.exit.transform(t * 2) * (math.pi / 2) * sign
              : -(1 - Motion.standard.transform((t - 0.5) * 2)) * (math.pi / 2) * sign;
          final m = Matrix4.identity()..setEntry(3, 2, widget.perspective);
          if (widget.axis == FlipAxis.horizontal) {
            m.rotateY(angle);
          } else {
            m.rotateX(angle);
          }
          shown = Transform(
            alignment: Alignment.center,
            transform: m,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Offstage(offstage: !firstHalf, child: outgoing),
                Offstage(offstage: firstHalf, child: _current),
              ],
            ),
          );
        }
        return IgnorePointer(child: shown);
      },
    );
  }
}
