import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';

/// Asks [TriviaDoodles] for a one-off reaction: [cheer] throws them up in a spin, [startle]
/// makes them jump on the spot.
class DoodleController extends ChangeNotifier {
  DoodleReaction? _reaction;
  int _tick = 0;

  DoodleReaction? get reaction => _reaction;
  int get tick => _tick;

  void cheer() => _react(DoodleReaction.cheer);

  void startle() => _react(DoodleReaction.startle);

  void _react(DoodleReaction r) {
    _reaction = r;
    _tick++;
    notifyListeners();
  }
}

enum DoodleReaction { cheer, startle }

/// (emoji, x, y as fractions of the screen, size, phase).
const _doodles = <(String, double, double, double, double)>[
  ('❓', 0.06, 0.05, 30, 0.0),
  ('💡', 0.84, 0.09, 28, 0.35),
  ('🧠', 0.88, 0.40, 26, 0.7),
  ('🎲', 0.03, 0.34, 24, 0.15),
  ('⭐', 0.50, 0.015, 20, 0.55),
  ('🏆', 0.05, 0.70, 26, 0.85),
  ('🎯', 0.86, 0.76, 26, 0.25),
  ('✨', 0.46, 0.93, 22, 0.6),
];

/// Trivia doodles that drift and bob behind an auth screen. Pure decoration: they ignore
/// touches, and without decorative motion they hold still and own no ticker.
class TriviaDoodles extends StatefulWidget {
  const TriviaDoodles({super.key, this.controller, this.opacity = 0.5});

  final DoodleController? controller;
  final double opacity;

  @override
  State<TriviaDoodles> createState() => _TriviaDoodlesState();
}

class _TriviaDoodlesState extends State<TriviaDoodles> with TickerProviderStateMixin {
  AnimationController? _drift;
  AnimationController? _react;
  DoodleReaction? _reaction;

  @override
  void initState() {
    super.initState();
    widget.controller?.addListener(_onReact);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final live = context.motion.decor;
    if (live && _drift == null) {
      _drift = AnimationController(vsync: this, duration: const Duration(seconds: 14))..repeat();
      _react = AnimationController(vsync: this, duration: Motion.celebrate);
    } else if (!live && _drift != null) {
      _drift?.dispose();
      _react?.dispose();
      _drift = null;
      _react = null;
    }
  }

  @override
  void didUpdateWidget(TriviaDoodles oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.removeListener(_onReact);
      widget.controller?.addListener(_onReact);
    }
  }

  void _onReact() {
    final react = _react;
    if (react == null) return;
    _reaction = widget.controller?.reaction;
    react.forward(from: 0);
  }

  @override
  void dispose() {
    widget.controller?.removeListener(_onReact);
    _drift?.dispose();
    _react?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final drift = _drift;
    final react = _react;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Opacity(
          opacity: widget.opacity,
          child: RepaintBoundary(
            child: LayoutBuilder(
              builder: (context, box) => Stack(
                children: [
                  for (final (i, (emoji, x, y, size, phase)) in _doodles.indexed)
                    Positioned(
                      left: x * box.maxWidth,
                      top: y * box.maxHeight,
                      child: drift == null || react == null
                          ? Transform.rotate(
                              angle: (phase - 0.5) * 0.5,
                              child: LammaEmoji(emoji, size: size),
                            )
                          : AnimatedBuilder(
                              animation: Listenable.merge([drift, react]),
                              builder: (_, child) => Transform(
                                alignment: Alignment.center,
                                transform: _transform(i, phase, drift.value, react.value),
                                child: child,
                              ),
                              child: LammaEmoji(emoji, size: size),
                            ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Matrix4 _transform(int i, double phase, double t, double r) {
    final a = 2 * math.pi * (t + phase);
    var dx = math.sin(a) * 7;
    var dy = math.cos(a * 2) * 9;
    var angle = math.sin(a + phase) * 0.18;
    var scale = 1.0;
    if (r > 0 && r < 1) {
      switch (_reaction) {
        case DoodleReaction.cheer:
          // Up, a full turn, and back down, each doodle a beat after the last.
          final local = ((r - i * 0.04) / 0.7).clamp(0.0, 1.0);
          dy -= math.sin(local * math.pi) * 46;
          angle += local * 2 * math.pi;
          scale += math.sin(local * math.pi) * 0.35;
        case DoodleReaction.startle:
          final fade = 1 - r;
          dx += math.sin(r * math.pi * 10) * 6 * fade;
          dy -= math.sin(math.min(r * 3, 1) * math.pi) * 14;
          scale += math.sin(math.min(r * 3, 1) * math.pi) * 0.2;
        case null:
          break;
      }
    }
    return Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..rotateZ(angle)
      ..scaleByDouble(scale, scale, 1, 1);
  }
}
