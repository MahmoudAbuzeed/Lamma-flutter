import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/game.dart';

/// What a game looks like when it is played, as a small moving picture: a pin dropping on the
/// globe, or tiles lifting off a picture. It stands still with reduced motion.
class GameDemo extends StatefulWidget {
  const GameDemo({required this.game, super.key});

  final GameKey game;

  static const double height = 132;

  @override
  State<GameDemo> createState() => _GameDemoState();
}

class _GameDemoState extends State<GameDemo> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
    // Where it rests when nothing moves: the pin is down, half the tiles are up.
    value: 0.5,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (context.motion.decor) {
      if (!_ctrl.isAnimating) _ctrl.repeat();
    } else {
      _ctrl
        ..stop()
        ..value = 0.5;
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: SizedBox(
        height: GameDemo.height,
        child: Center(
          child: switch (widget.game) {
            GameKey.whereIsIt => _PinDemo(_ctrl),
            GameKey.hiddenPicture => _TilesDemo(_ctrl),
          },
        ),
      ),
    ),
  );
}

class _PinDemo extends StatelessWidget {
  const _PinDemo(this.at);

  final Animation<double> at;

  /// Where the pin lands, from the middle of the globe.
  static const _spots = [Offset(12, -14), Offset(-22, 6), Offset(20, 16)];

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: GameDemo.height,
      child: Stack(
        alignment: Alignment.center,
        children: [
          const LammaEmoji('🌍', size: 116),
          AnimatedBuilder(
            animation: at,
            builder: (context, child) {
              final turn = at.value * _spots.length;
              final spot = _spots[turn.floor() % _spots.length];
              final t = turn - turn.floorToDouble();
              final drop = Motion.back.transform((t / 0.35).clamp(0.0, 1.0));
              final gone = ((t - 0.85) / 0.15).clamp(0.0, 1.0);
              return Transform.translate(
                // The tip of the pin, not its middle, is on the spot.
                offset: spot.translate(0, -18 - 46 * (1 - drop)),
                child: Opacity(
                  opacity: ((t / 0.12).clamp(0.0, 1.0) * (1 - gone)).clamp(0.0, 1.0),
                  child: child,
                ),
              );
            },
            child: const LammaEmoji('📍', size: 44),
          ),
        ],
      ),
    );
  }
}

class _TilesDemo extends StatelessWidget {
  const _TilesDemo(this.at);

  final Animation<double> at;

  static const _columns = 4;
  static const _rows = 3;

  /// The order the tiles lift in: the edges first, as in the game.
  static const _order = [3, 8, 0, 11, 4, 2, 9, 7, 1, 10, 5, 6];

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.amethyst);
    return ClipRRect(
      borderRadius: BorderRadius.circular(LammaRadius.lg),
      child: SizedBox(
        width: 168,
        height: 126,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: context.colors.surface),
            const Center(child: LammaEmoji('🦉', size: 104)),
            AnimatedBuilder(
              animation: at,
              builder: (context, _) {
                // Up one by one, then down together for the next picture.
                final up = (at.value / 0.8).clamp(0.0, 1.0) * _order.length;
                final down = ((at.value - 0.92) / 0.08).clamp(0.0, 1.0);
                return Stack(
                  children: [
                    for (final (turn, tile) in _order.indexed)
                      Positioned(
                        left: 168 / _columns * (tile % _columns),
                        top: 126 / _rows * (tile ~/ _columns),
                        width: 168 / _columns,
                        height: 126 / _rows,
                        child: Opacity(
                          opacity: math.max(down, 1 - (up - turn).clamp(0.0, 1.0)),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: (tile % _columns + tile ~/ _columns).isEven
                                  ? pane.top
                                  : Color.lerp(pane.top, pane.bottom, 0.55),
                              border: Border.all(
                                color: pane.on.withValues(alpha: 0.28),
                                width: 0.5,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
