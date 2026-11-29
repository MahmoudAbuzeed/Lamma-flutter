import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'motion_scale.dart';
import 'motion_tokens.dart';

/// Flies a few copies of [sprite] from [from] to [to] along cubic curves
/// (the coin-to-wallet moment). Transform-only, runs in the root overlay.
abstract final class FlyTo {
  static Future<void> run(
    BuildContext context, {
    required GlobalKey from,
    required GlobalKey to,
    required Widget sprite,
    int count = 6,
    Duration duration = Motion.slow,
    VoidCallback? onEachLanded,
  }) {
    final a = _center(from);
    if (a == null) {
      onEachLanded?.call();
      return Future.value();
    }
    return runFrom(
      context,
      from: a,
      to: to,
      sprite: sprite,
      count: count,
      duration: duration,
      onEachLanded: onEachLanded,
    );
  }

  /// Same flight from a global point (the tapped option's centre).
  static Future<void> runFrom(
    BuildContext context, {
    required Offset from,
    required GlobalKey to,
    required Widget sprite,
    int count = 1,
    Duration duration = Motion.slow,
    VoidCallback? onEachLanded,
  }) async {
    if (!context.motion.decor) {
      onEachLanded?.call();
      return;
    }
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    final a = from;
    final b = _center(to);
    if (overlay == null || b == null) {
      onEachLanded?.call();
      return;
    }
    final done = <Future<void>>[];
    for (var i = 0; i < count; i++) {
      late OverlayEntry entry;
      final completer = _Completer();
      entry = OverlayEntry(
        builder: (_) => IgnorePointer(
          child: Stack(
            children: [
              _Flyer(
                from: a,
                to: b,
                delay: Motion.staggerItem * i,
                duration: duration,
                seed: i,
                sprite: sprite,
                onDone: () {
                  entry.remove();
                  onEachLanded?.call();
                  completer.complete();
                },
              ),
            ],
          ),
        ),
      );
      overlay.insert(entry);
      done.add(completer.future);
    }
    await Future.wait(done);
  }

  static Offset? _center(GlobalKey key) {
    final ctx = key.currentContext;
    return ctx == null ? null : centerOf(ctx);
  }

  /// Global centre of the render box behind [context], once it has a size.
  static Offset? centerOf(BuildContext context) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    return box.localToGlobal(box.size.center(Offset.zero));
  }
}

class _Completer {
  final _c = Future<void>.value;
  bool _done = false;
  final List<void Function()> _waiters = [];

  Future<void> get future {
    if (_done) return _c();
    final completer = Completer<void>();
    _waiters.add(completer.complete);
    return completer.future;
  }

  void complete() {
    _done = true;
    for (final w in _waiters) {
      w();
    }
    _waiters.clear();
  }
}

class _Flyer extends StatefulWidget {
  const _Flyer({
    required this.from,
    required this.to,
    required this.delay,
    required this.duration,
    required this.seed,
    required this.sprite,
    required this.onDone,
  });

  final Offset from;
  final Offset to;
  final Duration delay;
  final Duration duration;
  final int seed;
  final Widget sprite;
  final VoidCallback onDone;

  @override
  State<_Flyer> createState() => _FlyerState();
}

class _FlyerState extends State<_Flyer> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late final Offset _control;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random(widget.seed);
    final mid = Offset.lerp(widget.from, widget.to, 0.5)!;
    _control = mid + Offset((rnd.nextDouble() - 0.5) * 160, -120 - rnd.nextDouble() * 80);
    Future<void>.delayed(widget.delay, () {
      if (mounted) _ctrl.forward().whenComplete(widget.onDone);
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Offset _bezier(double t) {
    final u = 1 - t;
    return widget.from * (u * u) + _control * (2 * u * t) + widget.to * (t * t);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = Motion.emphasized.transform(_ctrl.value);
        final p = _bezier(t);
        final scale = 1 - 0.4 * t;
        return Positioned(
          left: 0,
          top: 0,
          child: Transform.translate(
            offset: Offset(p.dx - 12, p.dy - 12),
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: RepaintBoundary(child: widget.sprite),
    );
  }
}
