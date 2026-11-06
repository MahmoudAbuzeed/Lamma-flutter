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
  int _serial = 0;
  late _Slot _current = _Slot(widget.child, _serial);
  _Slot? _outgoing;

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
    if (Widget.canUpdate(_current.child, widget.child)) {
      _current = _Slot(widget.child, _current.id);
      return;
    }
    final next = _Slot(widget.child, ++_serial);
    if (!context.motion.structure) {
      _ctrl.stop();
      _current = next;
      _outgoing = null;
      return;
    }
    _outgoing = _current;
    _current = next;
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  // The tree has the same shape idle and mid-turn, and each child keeps its keyed slot, so
  // starting or ending a turn never remounts the live child (or its GlobalKeys).
  Widget _slot(_Slot slot, {required bool shown, required double opacity}) => KeyedSubtree(
    key: ValueKey(slot.id),
    child: Offstage(
      offstage: !shown,
      child: Opacity(opacity: opacity, child: slot.child),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final turn = widget.flip && context.motion == MotionScale.full;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final sign = widget.axis == FlipAxis.horizontal && rtl ? -1.0 : 1.0;
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final outgoing = _outgoing;
        final t = _ctrl.value;
        final firstHalf = t < 0.5;
        final m = Matrix4.identity();
        var outShown = false;
        var inShown = true;
        var outOpacity = 1.0;
        var inOpacity = 1.0;
        if (outgoing != null && turn) {
          final angle = firstHalf
              ? Motion.exit.transform(t * 2) * (math.pi / 2) * sign
              : -(1 - Motion.standard.transform((t - 0.5) * 2)) * (math.pi / 2) * sign;
          m.setEntry(3, 2, widget.perspective);
          if (widget.axis == FlipAxis.horizontal) {
            m.rotateY(angle);
          } else {
            m.rotateX(angle);
          }
          outShown = firstHalf;
          inShown = !firstHalf;
        } else if (outgoing != null) {
          outShown = true;
          outOpacity = 1 - Motion.standard.transform(t);
          inOpacity = Motion.standard.transform(t);
        }
        return IgnorePointer(
          ignoring: outgoing != null,
          child: Transform(
            alignment: Alignment.center,
            transform: m,
            child: Stack(
              alignment: Alignment.center,
              fit: StackFit.passthrough,
              children: [
                if (outgoing != null) _slot(outgoing, shown: outShown, opacity: outOpacity),
                _slot(_current, shown: inShown, opacity: inOpacity),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Slot {
  const _Slot(this.child, this.id);

  final Widget child;
  final int id;
}
