import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_scale.dart';

/// Drives a [Shake]; call [shake] on a wrong answer.
class ShakeController extends ChangeNotifier {
  int _tick = 0;
  int get tick => _tick;

  void shake() {
    _tick++;
    notifyListeners();
  }
}

/// Horizontal sine shake, three cycles, 280 ms. Reduced motion skips the
/// movement; pair it with a color flash so the feedback survives.
class Shake extends StatefulWidget {
  const Shake({required this.controller, required this.child, super.key, this.amplitude = 6});

  final ShakeController controller;
  final Widget child;
  final double amplitude;

  @override
  State<Shake> createState() => _ShakeState();
}

class _ShakeState extends State<Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onShake);
  }

  @override
  void didUpdateWidget(Shake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onShake);
      widget.controller.addListener(_onShake);
    }
  }

  void _onShake() {
    if (!mounted || context.motion != MotionScale.full) return;
    _anim.forward(from: 0);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onShake);
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value;
        final dx = math.sin(t * math.pi * 6) * widget.amplitude * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}

/// Shakes once each time [trigger] turns on; for feedback states that are already in the
/// widget tree (a wrong option tile) so every tile does not need its own controller.
class ShakeOnce extends StatefulWidget {
  const ShakeOnce({required this.trigger, required this.child, super.key, this.amplitude = 6});

  final bool trigger;
  final Widget child;
  final double amplitude;

  @override
  State<ShakeOnce> createState() => _ShakeOnceState();
}

class _ShakeOnceState extends State<ShakeOnce> with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );

  @override
  void didUpdateWidget(ShakeOnce oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.trigger && widget.trigger && context.motion == MotionScale.full) {
      _anim.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, child) {
        final t = _anim.value;
        final dx = math.sin(t * math.pi * 6) * widget.amplitude * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
