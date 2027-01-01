import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../boards/presentation/ink_canvas.dart';
import '../domain/game.dart';

/// What a game looks like when it is played, as a small moving picture: a pin dropping on the
/// globe, tiles lifting off a picture, the one thing two cards share. It stands still with reduced motion.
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
            GameKey.quickEye => _EyeDemo(_ctrl),
            GameKey.spotTheDifference => _DiffDemo(_ctrl),
            GameKey.memoryPairs => _MemoryDemo(_ctrl),
            GameKey.drawAndGuess => _DrawDemo(_ctrl),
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

/// A ring that grows onto a thing and goes again, once every turn of [at].
class _Ring extends StatelessWidget {
  const _Ring({required this.at, required this.size, required this.child});

  final Animation<double> at;
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.teal);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          child,
          AnimatedBuilder(
            animation: at,
            builder: (context, child) {
              final on = Motion.back.transform(((at.value - 0.3) / 0.12).clamp(0.0, 1.0));
              final off = ((at.value - 0.9) / 0.1).clamp(0.0, 1.0);
              return Opacity(
                opacity: (on.clamp(0.0, 1.0) * (1 - off)).clamp(0.0, 1.0),
                child: Transform.scale(scale: 1.5 - 0.5 * on, child: child),
              );
            },
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: pane.top, width: 4),
              ),
              child: SizedBox.square(dimension: size),
            ),
          ),
        ],
      ),
    );
  }
}

class _EyeDemo extends StatelessWidget {
  const _EyeDemo(this.at);

  final Animation<double> at;

  /// The cat is on both.
  static const _cards = [
    [('🍉', Offset(-18, -24)), ('🐈', Offset(20, 2)), ('⚽', Offset(-16, 22))],
    [('🐈', Offset(-20, 8)), ('🎈', Offset(16, -22)), ('🍕', Offset(18, 24))],
  ];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, card) in _cards.indexed) ...[
        if (i > 0) const SizedBox(width: LammaSpace.md),
        Container(
          width: 118,
          height: 118,
          decoration: BoxDecoration(shape: BoxShape.circle, color: context.colors.surface),
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final (emoji, offset) in card)
                Transform.translate(
                  offset: offset,
                  child: emoji == '🐈'
                      ? _Ring(at: at, size: 46, child: LammaEmoji(emoji, size: 34))
                      : LammaEmoji(emoji, size: 34),
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

class _DiffDemo extends StatelessWidget {
  const _DiffDemo(this.at);

  final Animation<double> at;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final changed in const [false, true]) ...[
        if (changed) const SizedBox(width: LammaSpace.sm),
        Container(
          width: 124,
          height: 104,
          decoration: BoxDecoration(
            color: context.colors.surface,
            borderRadius: BorderRadius.circular(LammaRadius.md),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: const Offset(-34, 18),
                child: const LammaEmoji('🍕', size: 36),
              ),
              Transform.translate(
                offset: const Offset(4, 22),
                child: const LammaEmoji('🍌', size: 36),
              ),
              Transform.translate(
                offset: const Offset(36, -16),
                child: _Ring(at: at, size: 46, child: LammaEmoji(changed ? '🍋' : '🍉', size: 32)),
              ),
              Transform.translate(
                offset: const Offset(-24, -24),
                child: const LammaEmoji('🍇', size: 34),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

class _MemoryDemo extends StatelessWidget {
  const _MemoryDemo(this.at);

  final Animation<double> at;

  /// The two that turn over, among the closed ones.
  static const _open = {1: '🦁', 4: '🦁'};

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.sapphire);
    final closed = DecoratedBox(
      decoration: BoxDecoration(
        color: pane.top,
        borderRadius: BorderRadius.circular(LammaRadius.sm),
        border: Border.all(color: pane.on.withValues(alpha: 0.4)),
      ),
      child: Center(
        child: Icon(LammaIcons.sparkle, size: 20, color: pane.on.withValues(alpha: 0.6)),
      ),
    );
    return SizedBox(
      width: 168,
      height: 128,
      child: AnimatedBuilder(
        animation: at,
        builder: (context, _) => GridView.count(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.85,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (var i = 0; i < 6; i++)
              if (_open[i] case final face?)
                _half(
                  // The second turns a beat after the first; both close together.
                  ((at.value - (i == 1 ? 0.12 : 0.34)) / 0.1).clamp(0.0, 1.0) *
                      (1 - ((at.value - 0.9) / 0.08).clamp(0.0, 1.0)),
                  closed: closed,
                  open: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.colors.surface,
                      borderRadius: BorderRadius.circular(LammaRadius.sm),
                    ),
                    child: Center(child: LammaEmoji(face, size: 34)),
                  ),
                )
              else
                closed,
          ],
        ),
      ),
    );
  }

  static Widget _half(double t, {required Widget closed, required Widget open}) => Transform(
    alignment: Alignment.center,
    transform: Matrix4.diagonal3Values(math.max(0.02, (1 - 2 * t).abs()), 1, 1),
    child: t < 0.5 ? closed : open,
  );
}

/// A sun draws itself on the paper, and is recognised.
class _DrawDemo extends StatelessWidget {
  const _DrawDemo(this.at);

  final Animation<double> at;

  static final _sun = <List<int>>[
    [
      for (var i = 0; i <= 16; i++) ...[
        (50 + 20 * math.cos(i * math.pi / 8)).round(),
        (50 + 20 * math.sin(i * math.pi / 8)).round(),
      ],
    ],
    for (var i = 0; i < 8; i++)
      [
        for (final r in const [29, 42]) ...[
          (50 + r * math.cos(i * math.pi / 4)).round(),
          (50 + r * math.sin(i * math.pi / 4)).round(),
        ],
      ],
  ];

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox.square(
        dimension: 124,
        child: DoodlePaper(
          lines: _sun,
          side: 100,
          stroke: 3,
          shown: CurvedAnimation(parent: at, curve: const Interval(0.05, 0.5)),
        ),
      ),
      const SizedBox(width: LammaSpace.lg),
      AnimatedBuilder(
        animation: at,
        builder: (context, child) {
          final on = Motion.back.transform(((at.value - 0.38) / 0.1).clamp(0.0, 1.0));
          final off = ((at.value - 0.92) / 0.08).clamp(0.0, 1.0);
          return Opacity(
            opacity: (on.clamp(0.0, 1.0) * (1 - off)).clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.4 + 0.6 * on, child: child),
          );
        },
        child: const Stack(
          alignment: Alignment.center,
          children: [
            LammaEmoji('💬', size: 92),
            Padding(padding: EdgeInsets.only(bottom: 12), child: LammaEmoji('☀️', size: 40)),
          ],
        ),
      ),
    ],
  );
}
