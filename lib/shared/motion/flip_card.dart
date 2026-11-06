import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_scale.dart';
import 'motion_tokens.dart';

/// Which way a card turns. [horizontal] rotates around the vertical axis (a page turn) and
/// follows the reading direction; [vertical] rotates around the horizontal axis.
enum FlipAxis { horizontal, vertical }

/// A two-faced card driven by [flipped]. Both faces are always laid out so the hidden one
/// keeps its state and size; only the visible face paints and takes taps.
///
/// Reduced motion crosses the faces instead of turning; [MotionScale.off] swaps at once.
class FlipCard extends StatefulWidget {
  const FlipCard({
    required this.front,
    required this.back,
    required this.flipped,
    super.key,
    this.onFlip,
    this.onFlipped,
    this.axis = FlipAxis.horizontal,
    this.duration = Motion.bouncy,
    this.curve = Motion.emphasized,
    this.perspective = 0.001,
  });

  final Widget front;
  final Widget back;
  final bool flipped;

  /// Tap anywhere on the card. Null adds no gesture at all, so the faces own their taps.
  final VoidCallback? onFlip;

  /// Fires when a turn lands on a face (`true` = back is showing).
  final ValueChanged<bool>? onFlipped;
  final FlipAxis axis;
  final Duration duration;
  final Curve curve;
  final double perspective;

  @override
  State<FlipCard> createState() => _FlipCardState();
}

class _FlipCardState extends State<FlipCard> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.flipped ? 1 : 0,
  );

  @override
  void initState() {
    super.initState();
    _ctrl.addStatusListener(_onStatus);
  }

  // After the frame: an instant swap lands inside didUpdateWidget, and a listener that
  // changes state (draw again, play a cue) must not do so while the tree is building.
  void _onStatus(AnimationStatus status) {
    final back = switch (status) {
      AnimationStatus.completed => true,
      AnimationStatus.dismissed => false,
      _ => null,
    };
    if (back == null || widget.onFlipped == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onFlipped?.call(back);
    });
  }

  @override
  void didUpdateWidget(FlipCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) _ctrl.duration = widget.duration;
    if (oldWidget.flipped == widget.flipped) return;
    final target = widget.flipped ? 1.0 : 0.0;
    if (context.motion == MotionScale.full) {
      _ctrl.animateTo(target);
    } else {
      _ctrl.value = target;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scale = context.motion;
    final Widget body;
    if (scale != MotionScale.full) {
      // Same two-face stack as the turn (so both faces keep the card's constraints), crossing
      // over instead of rotating; off motion swaps at once.
      final fade = scale == MotionScale.reduced;
      body = Stack(
        alignment: Alignment.center,
        children: [
          _Face(visible: !widget.flipped, fade: fade, child: widget.front),
          _Face(visible: widget.flipped, fade: fade, child: widget.back),
        ],
      );
    } else {
      final rtl = Directionality.of(context) == TextDirection.rtl;
      final sign = widget.axis == FlipAxis.horizontal && rtl ? -1.0 : 1.0;
      body = AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = widget.curve.transform(_ctrl.value);
          final angle = t * math.pi * sign;
          final showBack = t > 0.5;
          final turn = Matrix4.identity()..setEntry(3, 2, widget.perspective);
          final unturn = Matrix4.identity();
          if (widget.axis == FlipAxis.horizontal) {
            turn.rotateY(angle);
            unturn.rotateY(math.pi);
          } else {
            turn.rotateX(angle);
            unturn.rotateX(math.pi);
          }
          return IgnorePointer(
            ignoring: _ctrl.isAnimating,
            child: Transform(
              alignment: Alignment.center,
              transform: turn,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  _Face(visible: !showBack, child: widget.front),
                  Transform(
                    alignment: Alignment.center,
                    transform: unturn,
                    child: _Face(visible: showBack, child: widget.back),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }
    if (widget.onFlip == null) return body;
    return GestureDetector(behavior: HitTestBehavior.opaque, onTap: widget.onFlip, child: body);
  }
}

/// Keeps a hidden face alive (state, layout) without painting or hit-testing it.
class _Face extends StatelessWidget {
  const _Face({required this.visible, required this.child, this.fade = false});

  final bool visible;
  final Widget child;

  /// Cross-fade between faces (reduced motion) instead of an instant swap.
  final bool fade;

  @override
  Widget build(BuildContext context) {
    // Offstage keeps the face's state and lays it out, but finders, hit tests and semantics
    // skip it, so a hidden back never doubles a title or a Play button.
    if (!fade) return Offstage(offstage: !visible, child: child);
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeSemantics(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: Motion.base,
          curve: Motion.standard,
          child: child,
        ),
      ),
    );
  }
}
