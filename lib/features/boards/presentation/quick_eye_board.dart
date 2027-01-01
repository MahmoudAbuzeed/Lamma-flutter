import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// «العين السريعة»: two round cards of eight pictures, one of them on both. The picture is
/// tapped on either card.
class QuickEyeBoard extends StatelessWidget {
  const QuickEyeBoard({
    required this.cards,
    required this.round,
    super.key,
    this.shared,
    this.missed,
    this.onTap,
  });

  final List<List<String>> cards;

  /// The deal: a new one brings new cards in.
  final int round;

  /// Once the deal is over, the picture on both cards: it stands out and the others fade.
  final String? shared;

  /// What this player tapped last and was wrong about.
  final String? missed;
  final ValueChanged<String>? onTap;

  @override
  Widget build(BuildContext context) {
    if (cards.length < 2) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, box) {
        const gap = LammaSpace.md;
        final tall = box.maxHeight >= box.maxWidth;
        final size = math
            .max(
              0,
              tall
                  ? math.min(box.maxWidth - LammaSpace.gutter * 2, (box.maxHeight - gap) / 2)
                  : math.min(box.maxHeight, (box.maxWidth - gap - LammaSpace.gutter * 2) / 2),
            )
            .toDouble();
        final children = [
          for (final (i, card) in cards.take(2).indexed)
            PopIn(
              key: ValueKey('eye-$round-$i'),
              child: _EyeCard(
                symbols: card,
                size: size,
                shared: shared,
                missed: missed,
                onTap: onTap,
              ),
            ),
        ];
        return Center(
          child: Flex(
            direction: tall ? Axis.vertical : Axis.horizontal,
            mainAxisSize: MainAxisSize.min,
            children: [
              children[0],
              const SizedBox.square(dimension: gap),
              children[1],
            ],
          ),
        );
      },
    );
  }
}

class _EyeCard extends StatelessWidget {
  const _EyeCard({
    required this.symbols,
    required this.size,
    required this.shared,
    required this.missed,
    required this.onTap,
  });

  final List<String> symbols;
  final double size;
  final String? shared;
  final String? missed;
  final ValueChanged<String>? onTap;

  /// Where the pictures go: one in the middle, the rest around it. Each card turns them its
  /// own way and in its own sizes, the same on every phone: nothing of it is drawn by lot.
  Iterable<({String symbol, Offset at, double size, double turn})> get _places sync* {
    final seed = symbols.fold(7, (h, s) => (h * 31 + s.runes.first) & 0xFFFFFF);
    final around = symbols.length - 1;
    final start = (seed % 360) * math.pi / 180;
    for (final (i, symbol) in symbols.indexed) {
      final n = (seed >> i) + i * 37 + symbol.runes.first;
      // Never so turned that it is hard to know, as a clock or an arrow on its head would be.
      final turn = ((n % 9) - 4) * 0.13;
      if (i == 0) {
        yield (symbol: symbol, at: Offset.zero, size: 0.25, turn: turn);
      } else {
        final angle = start + (i - 1) * 2 * math.pi / around;
        yield (
          symbol: symbol,
          at: Offset(math.cos(angle), math.sin(angle)) * 0.335,
          size: 0.17 + (n % 4) * 0.02,
          turn: turn,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final over = shared != null;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surface,
        border: Border.all(color: c.hairline),
        boxShadow: [
          BoxShadow(
            color: c.shadow.withValues(alpha: 0.10),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final p in _places)
            Transform.translate(
              offset: p.at * size,
              child: _EyeSymbol(
                symbol: p.symbol,
                size: p.size * size,
                turn: p.turn,
                hit: p.symbol == shared,
                faded: over && p.symbol != shared,
                missed: !over && p.symbol == missed,
                onTap: over || onTap == null ? null : () => onTap!(p.symbol),
              ),
            ),
        ],
      ),
    );
  }
}

class _EyeSymbol extends StatelessWidget {
  const _EyeSymbol({
    required this.symbol,
    required this.size,
    required this.turn,
    required this.hit,
    required this.faded,
    required this.missed,
    required this.onTap,
  });

  final String symbol;
  final double size;
  final double turn;
  final bool hit;
  final bool faded;
  final bool missed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final still = !context.motion.structure;
    // A thumb takes more than the picture; the ring leaves room for it.
    final reach = math.max(size * 1.2, math.min(48, size * 1.35)).toDouble();
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: symbol,
      child: GestureDetector(
        // The finger down counts: this game is won by a fraction of a second.
        onTapDown: onTap == null ? null : (_) => onTap!(),
        behavior: HitTestBehavior.opaque,
        child: SizedBox.square(
          dimension: reach,
          child: AnimatedOpacity(
            opacity: faded ? 0.18 : 1,
            duration: still ? Duration.zero : Motion.fast,
            child: AnimatedScale(
              scale: hit ? 1.25 : 1,
              duration: still ? Duration.zero : Motion.snappy,
              curve: Motion.back,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: hit
                      ? c.correctSoft
                      : missed
                      ? c.wrongSoft
                      : null,
                  border: hit || missed
                      ? Border.all(color: hit ? c.correct : c.wrong, width: 3)
                      : null,
                ),
                child: Center(
                  child: Transform.rotate(
                    angle: turn,
                    child: LammaEmoji(symbol, size: size),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The line over the cards once a deal is over.
String eyeOutcome(L10n l10n, {required bool mine, String? winner}) => mine
    ? l10n.boardYouFound
    : winner == null || winner.isEmpty
    ? l10n.boardNobody
    : l10n.boardFoundBy(winner);
