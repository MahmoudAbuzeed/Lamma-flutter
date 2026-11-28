import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';

/// What a slide is about, as art on a row of paper tiles that rise in one after another. The
/// tiles share the width, so five fit a narrow phone and three stay a comfortable size. A
/// tapped tile does a little spin.
class IntroArtStrip extends StatefulWidget {
  const IntroArtStrip({required this.emojis, super.key, this.onTileTap});

  final List<String> emojis;
  final VoidCallback? onTileTap;

  @override
  State<IntroArtStrip> createState() => _IntroArtStripState();
}

class _IntroArtStripState extends State<IntroArtStrip> {
  static const double _gap = LammaSpace.sm;
  static const double _maxTile = 72;
  static const double _minArt = 40;
  static const _step = Duration(milliseconds: 70);

  late List<int> _spins = List.filled(widget.emojis.length, 0);

  @override
  void didUpdateWidget(IntroArtStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emojis.length != widget.emojis.length) {
      _spins = List.filled(widget.emojis.length, 0);
    }
  }

  void _tap(int i) {
    widget.onTileTap?.call();
    if (context.motion.decor) setState(() => _spins[i]++);
  }

  @override
  Widget build(BuildContext context) {
    final decor = context.motion.decor;
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, box) {
          final n = widget.emojis.length;
          final tile = ((box.maxWidth - (n - 1) * _gap) / n).clamp(_minArt + 2, _maxTile);
          final art = (tile * 0.62).clamp(_minArt, tile - 2);
          return Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (final (i, emoji) in widget.emojis.indexed) ...[
                if (i > 0) const SizedBox(width: _gap),
                StaggerIn(
                  index: i,
                  step: _step,
                  slide: 0.25,
                  child: Squishy(
                    onTap: () => _tap(i),
                    pressedScale: 0.9,
                    child: _spun(
                      i,
                      decor,
                      SizedBox.square(
                        dimension: tile,
                        child: GlowCard(
                          padding: EdgeInsets.zero,
                          radius: LammaRadius.md,
                          child: Center(child: LammaEmoji(emoji, size: art)),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _spun(int i, bool decor, Widget tile) {
    if (!decor) return tile;
    return tile
        .animate(key: ValueKey(_spins[i]), autoPlay: _spins[i] > 0)
        .rotate(begin: 0, end: 1, duration: 600.ms, curve: Motion.back);
  }
}
