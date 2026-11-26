import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/lamma_feel.dart';
import 'motion_scale.dart';
import 'motion_tokens.dart';

/// Press feedback for anything tappable: sinks on pointer down and comes back with the
/// look's release (a short easeOutBack, or Blossom's jelly bounce). Uses a [Listener] so it
/// never fights gesture arenas.
class Squishy extends StatefulWidget {
  const Squishy({
    required this.child,
    super.key,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.pressedScale = 0.96,
    this.semanticLabel,
    this.pressedBuilder,
  });

  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;

  /// The scale at full press in the classic look; [LammaFeel.pressDepth] deepens it.
  final double pressedScale;
  final String? semanticLabel;

  /// Lets a parent draw a pressed state (the button lip) without a second controller.
  /// `pressed` runs 0..1 whatever the curve does, so it is safe to size insets from.
  final Widget Function(BuildContext context, double pressed, Widget child)? pressedBuilder;

  @override
  State<Squishy> createState() => _SquishyState();
}

class _SquishyState extends State<Squishy> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: Motion.instant,
    reverseDuration: Motion.snappy,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ctrl.reverseDuration = context.feel.releaseDuration;
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _down(PointerDownEvent _) {
    if (!widget.enabled) return;
    _ctrl.forward();
  }

  void _up(PointerEvent _) {
    if (!widget.enabled) return;
    _ctrl.reverse();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = context.motion != MotionScale.full;
    final feel = context.feel;
    final base = 1 - widget.pressedScale;
    final sink = math.min(base * feel.pressDepth, math.max(base, 0.08));
    final curved = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOut,
      reverseCurve: feel.releaseCurve,
    );
    return Semantics(
      button: widget.onTap != null,
      label: widget.semanticLabel,
      child: Listener(
        onPointerDown: _down,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled ? widget.onTap : null,
          onLongPress: widget.enabled ? widget.onLongPress : null,
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, child) {
              // The release curve overshoots; a value past 1 would turn the lip inset negative.
              final pressed = curved.value.clamp(0.0, 1.0);
              // Only a dip below 0 (the jelly rebound) reaches the scale; a press never sinks
              // deeper than pressedScale.
              final squash = curved.value.clamp(-1.0, 1.0);
              final inner = widget.pressedBuilder?.call(context, pressed, child!) ?? child!;
              if (reduced) {
                return Opacity(opacity: 1 - 0.15 * pressed, child: inner);
              }
              return Transform.scale(scale: 1 - sink * squash, child: inner);
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
