import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/board_models.dart';

/// «الفرق فين؟»: the two photos, one over the other (side by side when the screen is wide).
/// They zoom together, a tap counts on either, and a change found is ringed on both.
class DifferencesBoard extends StatefulWidget {
  const DifferencesBoard({
    required this.photo,
    super.key,
    this.found = const [],
    this.spots = const [],
    this.covered = false,
    this.colorOf,
    this.onTap,
  });

  final DiffPhoto photo;
  final List<DiffSpot> found;

  /// Once it is over, every change: the ones nobody found are ringed apart.
  final List<DiffSpot> spots;

  /// The photos are here and not to be seen yet: everyone starts together.
  final bool covered;

  /// A finder's colour; null draws every find as right.
  final Color Function(String? userId)? colorOf;

  /// The place tapped, as fractions of the photo's width and height.
  final void Function(double x, double y)? onTap;

  @override
  State<DifferencesBoard> createState() => _DifferencesBoardState();
}

class _DifferencesBoardState extends State<DifferencesBoard> {
  final _zoom = TransformationController();

  /// Where the last tap was, until it turns out to be a find or fades.
  Offset? _tap;
  Timer? _fade;

  static const double _credit = 34;

  @override
  void didUpdateWidget(DifferencesBoard old) {
    super.didUpdateWidget(old);
    if (old.photo.id != widget.photo.id) {
      _zoom.value = Matrix4.identity();
      _tap = null;
    }
    // The whole photo, to see where they all were.
    if (old.spots.isEmpty && widget.spots.isNotEmpty) _zoom.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _fade?.cancel();
    _zoom.dispose();
    super.dispose();
  }

  void _onTap(Offset at, Size size) {
    final x = (at.dx / size.width).clamp(0.0, 1.0);
    final y = (at.dy / size.height).clamp(0.0, 1.0);
    widget.onTap?.call(x, y);
    _fade?.cancel();
    setState(() => _tap = Offset(x, y));
    _fade = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _tap = null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final photo = widget.photo;
    final links = photo.links;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = LammaSpace.sm;
        final a = photo.aspect;
        final credit = photo.credit ?? '';
        final w = math.max(0, box.maxWidth - LammaSpace.sm * 2).toDouble();
        // The credit stands under the photos: over one it could hide a difference.
        final h = math.max(0, box.maxHeight - (credit.isEmpty ? 0 : _credit)).toDouble();
        final stacked = math.min(w, (h - gap) / 2 * a);
        final beside = math.min((w - gap) / 2, h * a);
        final tall = stacked >= beside;
        final width = math.max(1, tall ? stacked : beside).toDouble();
        final size = Size(width, width / a);
        Widget pane(int i) => _Photo(
          key: ValueKey('diff-$i'),
          link: i < links.length ? links[i] : null,
          size: size,
          zoom: _zoom,
          photo: photo,
          found: widget.found,
          spots: widget.spots,
          colorOf: widget.colorOf,
          tap: _tap,
          covered: widget.covered,
          onTap: widget.onTap == null || widget.covered ? null : (at) => _onTap(at, size),
        );
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flex(
                direction: tall ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                children: [
                  pane(0),
                  const SizedBox.square(dimension: gap),
                  pane(1),
                ],
              ),
              if (credit.isNotEmpty)
                SizedBox(
                  height: _credit,
                  child: Center(child: MediaCredit(credit: credit)),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({
    required this.link,
    required this.size,
    required this.zoom,
    required this.photo,
    required this.found,
    required this.spots,
    required this.colorOf,
    required this.tap,
    required this.covered,
    required this.onTap,
    super.key,
  });

  final String? link;
  final Size size;
  final TransformationController zoom;
  final DiffPhoto photo;
  final List<DiffSpot> found;
  final List<DiffSpot> spots;
  final Color Function(String?)? colorOf;
  final Offset? tap;
  final bool covered;
  final ValueChanged<Offset>? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(PaneHue.ruby);
    final foundAt = {for (final f in found) f.spot};
    return ClipRRect(
      borderRadius: BorderRadius.circular(LammaRadius.md),
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            InteractiveViewer(
              transformationController: zoom,
              maxScale: 3,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onTap == null ? null : (d) => onTap!(d.localPosition),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: c.surfaceRaised),
                    if (link != null)
                      Semantics(image: true, label: photo.alt, child: NetPicture(link!)),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _MarksPainter(
                          rings: [
                            for (final f in found)
                              (spot: f, color: colorOf?.call(f.userId) ?? c.correct),
                            for (final (i, s) in spots.indexed)
                              if (!foundAt.contains(i)) (spot: s, color: c.timerWarn),
                          ],
                          halo: c.surface,
                          tap: tap,
                          tapColor: c.wrong,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (covered)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [pane.top, pane.bottom],
                  ),
                ),
                child: const Center(child: LammaEmoji('🔍', size: 64)),
              ),
          ],
        ),
      ),
    );
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({
    required this.rings,
    required this.halo,
    required this.tap,
    required this.tapColor,
  });

  final List<({DiffSpot spot, Color color})> rings;
  final Color halo;
  final Offset? tap;
  final Color tapColor;

  @override
  void paint(Canvas canvas, Size size) {
    final under = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..color = halo.withValues(alpha: 0.85);
    for (final r in rings) {
      final at = Offset(r.spot.x * size.width, r.spot.y * size.height);
      final radius = math.max(r.spot.r * size.width, 14).toDouble();
      canvas
        ..drawCircle(at, radius, under)
        ..drawCircle(
          at,
          radius,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..color = r.color,
        );
    }
    final t = tap;
    // A tap that found something is already ringed.
    if (t == null) return;
    final at = Offset(t.dx * size.width, t.dy * size.height);
    for (final r in rings) {
      final d = (Offset(r.spot.x * size.width, r.spot.y * size.height) - at).distance;
      if (d <= math.max(r.spot.r, 0.07) * size.width) return;
    }
    const arm = 8.0;
    for (final (width, color) in [(6.0, halo), (3.0, tapColor)]) {
      final pen = Paint()
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..color = color;
      canvas
        ..drawLine(at + const Offset(-arm, -arm), at + const Offset(arm, arm), pen)
        ..drawLine(at + const Offset(arm, -arm), at + const Offset(-arm, arm), pen);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) => old.tap != tap || old.rings.length != rings.length;
}

/// How many changes are left, as five dots that fill.
class DiffDots extends StatelessWidget {
  const DiffDots({required this.total, required this.found, super.key, this.colorOf});

  final int total;
  final List<DiffSpot> found;
  final Color Function(String? userId)? colorOf;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < total; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: AnimatedContainer(
              duration: context.motion.structure ? Motion.snappy : Duration.zero,
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < found.length
                    ? colorOf?.call(found[i].userId) ?? c.correct
                    : c.surfaceRaised,
                border: Border.all(color: i < found.length ? c.surface : c.outlineStrong),
              ),
            ),
          ),
      ],
    );
  }
}
