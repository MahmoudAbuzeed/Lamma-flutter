import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/board_models.dart';

/// «كروت الذاكرة»: the closed cards of a table. A card turned over shows a picture or a
/// riddle; the two of a pair stay open, in the colour of who found them.
class MemoryBoard extends StatelessWidget {
  const MemoryBoard({
    required this.table,
    super.key,
    this.open = const [],
    this.pair,
    this.colorOf,
    this.onTap,
  });

  final List<MemoryCard> table;
  final List<int> open;

  /// How the two open cards went together; null while there are not two.
  final bool? pair;
  final Color Function(String? userId)? colorOf;
  final ValueChanged<int>? onTap;

  static const double _gap = 8;

  /// Width to height of a card: a riddle needs the height.
  static const double _shape = 0.82;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final n = table.length;
        if (n == 0) return const SizedBox.shrink();
        final w = box.maxWidth - LammaSpace.gutter * 2;
        final h = box.maxHeight;
        // Full rows only, in the columns that give the largest cards here.
        var columns = 1;
        var width = 0.0;
        for (final k in const [3, 4, 5, 6, 8, 10]) {
          if (n % k != 0) continue;
          final rows = n ~/ k;
          final fits = math.min((w - _gap * (k - 1)) / k, (h - _gap * (rows - 1)) / rows * _shape);
          if (fits > width) (columns, width) = (k, fits);
        }
        final height = width / _shape;
        return Center(
          child: SizedBox(
            width: columns * width + (columns - 1) * _gap,
            child: Wrap(
              spacing: _gap,
              runSpacing: _gap,
              alignment: WrapAlignment.center,
              children: [
                for (final (i, card) in table.indexed)
                  SizedBox(
                    width: width - 0.01,
                    height: height,
                    child: _MemoryTile(
                      key: ValueKey('memory-$i'),
                      number: i + 1,
                      card: card,
                      width: width,
                      missed: pair == false && open.contains(i),
                      color: card.takenBy == null ? null : colorOf?.call(card.takenBy),
                      onTap: onTap == null || card.face != null ? null : () => onTap!(i),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MemoryTile extends StatefulWidget {
  const _MemoryTile({
    required this.number,
    required this.card,
    required this.width,
    required this.missed,
    required this.color,
    required this.onTap,
    super.key,
  });

  final int number;
  final MemoryCard card;
  final double width;
  final bool missed;
  final Color? color;
  final VoidCallback? onTap;

  @override
  State<_MemoryTile> createState() => _MemoryTileState();
}

class _MemoryTileState extends State<_MemoryTile> {
  /// Stays on the back of the card while it turns over again.
  late MemoryFace? _face = widget.card.face;

  @override
  void didUpdateWidget(_MemoryTile old) {
    super.didUpdateWidget(old);
    _face = widget.card.face ?? _face;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final pane = context.pane(PaneHue.indigo);
    final taken = widget.card.takenBy != null;
    final face = _face;
    final radius = BorderRadius.circular(LammaRadius.md);
    final ring = taken
        ? widget.color ?? c.correct
        : widget.missed
        ? c.wrong
        : c.outline;
    return Semantics(
      button: true,
      enabled: widget.onTap != null,
      label: switch (widget.card.face) {
        null => l10n.memoryClosedCard(widget.number),
        final f => f.isPicture ? (f.name ?? f.art ?? '') : (f.text ?? ''),
      },
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: FlipCard(
          flipped: widget.card.face != null,
          duration: Motion.enter,
          front: SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [pane.top, pane.bottom],
                ),
                border: Border.all(color: pane.on.withValues(alpha: 0.25)),
              ),
              child: Center(
                child: Icon(
                  LammaIcons.sparkle,
                  size: widget.width * 0.38,
                  color: pane.on.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
          back: SizedBox.expand(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                color: c.surface,
                border: Border.all(color: ring, width: taken || widget.missed ? 3 : 1),
              ),
              child: Opacity(
                opacity: taken ? 0.6 : 1,
                child: Padding(
                  padding: const EdgeInsets.all(LammaSpace.xs + 2),
                  child: face == null
                      ? null
                      : face.isPicture
                      ? Center(child: LammaEmoji(face.art ?? '', size: widget.width * 0.66))
                      : _Clue(text: face.text ?? ''),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A riddle on a card. It is laid out at one size and fitted to the card, so a small card has
/// the same lines as a large one and never breaks a word.
class _Clue extends StatelessWidget {
  const _Clue({required this.text});

  final String text;

  static const double _width = 84;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        child: SizedBox(
          width: _width,
          child: Text(
            text,
            textAlign: TextAlign.center,
            textScaler: TextScaler.noScaling,
            style: LammaType.titleMd.copyWith(color: context.colors.textPrimary, height: 1.35),
          ),
        ),
      ),
    );
  }
}
