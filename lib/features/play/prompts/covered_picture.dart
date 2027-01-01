import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/media_credit.dart';
import '../../../shared/widgets/net_picture.dart';

/// The picture of «الصورة المستخبية»: covered by tiles that lift one after another while the
/// question's clock runs, the last one as it runs out. The order comes from the question's
/// id, so everyone in a room sees the same tiles lift at the same moment, and the tiles in
/// the middle, which say the most, go last. Once [uncovered] (answered, or revealed) the
/// whole picture shows with its credit.
class CoveredPicture extends StatefulWidget {
  const CoveredPicture({
    required this.url,
    required this.seed,
    required this.shownAt,
    required this.total,
    super.key,
    this.uncovered = false,
    this.credit,
    this.now = DateTime.now,
  });

  final String? url;

  /// The question's id: the order of the tiles is made from it.
  final String seed;

  /// When the question came up, and how long it runs. With no [shownAt] every tile stays down.
  final DateTime? shownAt;
  final Duration total;
  final bool uncovered;
  final String? credit;

  /// The clock [shownAt] is read on (a live match reads the server's).
  final DateTime Function() now;

  static const int columns = 6;
  static const int rows = 5;
  static const int tiles = columns * rows;

  /// Tiles already up [elapsed] into a question of [total]. The first lifts at once, so there
  /// is something to guess from, and the last with a tenth of the time left.
  static int liftedAt(Duration elapsed, Duration total) {
    if (elapsed.isNegative || total <= Duration.zero) return 0;
    final part = elapsed.inMilliseconds / (total.inMilliseconds * 0.9);
    return (1 + part * (tiles - 1)).floor().clamp(0, tiles);
  }

  /// The order the tiles lift in. The same on every phone: the hash is written out here,
  /// since `Object.hash` changes from one run to the next.
  static List<int> orderFor(String seed) {
    int hash(String s) {
      var h = 0x811c9dc5;
      for (final unit in s.codeUnits) {
        h = ((h ^ unit) * 0x01000193) & 0xffffffff;
      }
      // FNV leaves neighbouring tiles close together; this spreads them.
      h ^= h >> 15;
      h = (h * 0x2c1b3c6d) & 0xffffffff;
      return h ^ (h >> 12);
    }

    final keys = [
      for (var i = 0; i < tiles; i++)
        // The middle waits: its tiles draw from the later part of the range.
        hash('$seed:$i') / 0xffffffff * 0.65 + (_inMiddle(i) ? 0.35 : 0),
    ];
    return [for (var i = 0; i < tiles; i++) i]..sort((a, b) {
      final by = keys[a].compareTo(keys[b]);
      return by != 0 ? by : a - b;
    });
  }

  static bool _inMiddle(int tile) {
    final col = tile % columns;
    final row = tile ~/ columns;
    return col >= 2 && col < columns - 2 && row >= 1 && row < rows - 1;
  }

  @override
  State<CoveredPicture> createState() => _CoveredPictureState();
}

class _CoveredPictureState extends State<CoveredPicture> {
  late List<int> _order = CoveredPicture.orderFor(widget.seed);
  late int _lifted = _count();
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _wait();
  }

  @override
  void didUpdateWidget(CoveredPicture old) {
    super.didUpdateWidget(old);
    if (old.seed != widget.seed) _order = CoveredPicture.orderFor(widget.seed);
    _lifted = _count();
    _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _count() {
    if (widget.uncovered) return CoveredPicture.tiles;
    final since = widget.shownAt;
    if (since == null) return 0;
    return CoveredPicture.liftedAt(widget.now().difference(since), widget.total);
  }

  /// Wakes for the next tile only: the picture rests between two of them.
  void _wait() {
    _timer?.cancel();
    final since = widget.shownAt;
    if (widget.uncovered || since == null || _lifted >= CoveredPicture.tiles) return;
    final at = widget.total * 0.9 * (_lifted / (CoveredPicture.tiles - 1));
    final left = at - widget.now().difference(since);
    _timer = Timer(left < _tick ? _tick : left, () {
      if (!mounted) return;
      setState(() => _lifted = _count());
      _wait();
    });
  }

  static const _tick = Duration(milliseconds: 40);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(PaneHue.amethyst);
    final up = _order.take(_lifted).toSet();
    final url = widget.url;
    final credit = widget.credit;
    return Semantics(
      image: true,
      label: widget.uncovered ? null : context.l10n.pictureCovered,
      child: AspectRatio(
        aspectRatio: 4 / 3,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: ShapeDecoration(
            color: c.surfaceRaised,
            shape: LammaShape.squircle(LammaRadius.md),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url == null)
                const Center(child: LammaEmoji('🖼️', size: 40))
              else
                NetPicture(url, width: double.infinity, height: double.infinity),
              // No tiles over a missing picture: there is nothing to hide.
              if (url != null)
                IgnorePointer(
                  child: RepaintBoundary(
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final w = box.maxWidth / CoveredPicture.columns;
                        final h = box.maxHeight / CoveredPicture.rows;
                        return Stack(
                          children: [
                            for (var i = 0; i < CoveredPicture.tiles; i++)
                              Positioned(
                                left: w * (i % CoveredPicture.columns),
                                top: h * (i ~/ CoveredPicture.columns),
                                width: w,
                                height: h,
                                child: _Tile(
                                  key: ValueKey(i),
                                  up: up.contains(i),
                                  fill:
                                      (i % CoveredPicture.columns + i ~/ CoveredPicture.columns)
                                          .isEven
                                      ? pane.top
                                      : Color.lerp(pane.top, pane.bottom, 0.55)!,
                                  edge: pane.on.withValues(alpha: 0.28),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              // The credit can name what the picture is, so it waits for the whole picture.
              if (widget.uncovered && credit != null && credit.trim().isNotEmpty)
                PositionedDirectional(
                  end: LammaSpace.xs,
                  bottom: LammaSpace.xs,
                  child: MediaCredit(credit: credit),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One tile of the cover. It lifts away and fades; with reduced motion it is just gone.
class _Tile extends StatelessWidget {
  const _Tile({required this.up, required this.fill, required this.edge, super.key});

  final bool up;
  final Color fill;
  final Color edge;

  @override
  Widget build(BuildContext context) {
    final tile = DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: edge, width: 0.5),
      ),
    );
    final moves = context.motion.structure;
    return AnimatedOpacity(
      opacity: up ? 0 : 1,
      duration: moves ? Motion.base : Duration.zero,
      curve: Motion.standard,
      child: AnimatedScale(
        scale: up && moves ? 1.25 : 1,
        duration: moves ? Motion.base : Duration.zero,
        curve: Motion.standard,
        child: tile,
      ),
    );
  }
}
