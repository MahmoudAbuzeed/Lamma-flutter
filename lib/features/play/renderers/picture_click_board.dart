import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/media_credit.dart';
import '../../../shared/widgets/net_picture.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';

/// PICTURE_CLICK: pinch-zoom image with hotspots; the current prompt is
/// answered by tapping a region. Hit-testing runs in image pixels.
///
/// The picture fits the whole board and opens framed on its hotspots: a diagram
/// with wide margins would otherwise draw its parts small.
class PictureClickBoard extends ConsumerStatefulWidget {
  const PictureClickBoard({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<PictureClickBoard> createState() => _PictureClickBoardState();
}

class _PictureClickBoardState extends ConsumerState<PictureClickBoard> {
  final _viewer = TransformationController();
  String? _flashRegion;
  bool? _flashCorrect;

  /// The board size the opening frame was set for.
  Size? _framedFor;

  @override
  void dispose() {
    _viewer.dispose();
    super.dispose();
  }

  /// Zooms onto the box around every hotspot, once per board size.
  void _frame(Size board, Size displayed, double scale, List<Region> regions) {
    if (_framedFor == board) return;
    _framedFor = board;
    Rect? box;
    for (final r in regions) {
      final b = regionPath(r.shape)?.getBounds();
      if (b == null || b.isEmpty) continue;
      box = box?.expandToInclude(b) ?? b;
    }
    var matrix = Matrix4.identity();
    if (box != null) {
      final inset = Offset(
        (board.width - displayed.width) / 2,
        (board.height - displayed.height) / 2,
      );
      final target = Rect.fromLTWH(
        inset.dx + box.left * scale,
        inset.dy + box.top * scale,
        box.width * scale,
        box.height * scale,
      ).inflate(LammaSpace.lg);
      final zoom = math
          .min(board.width / target.width, board.height / target.height)
          .clamp(1.0, 3.0);
      // Centred on the hotspots, without showing past the board's edges.
      final tx = (board.width / 2 - target.center.dx * zoom).clamp(
        board.width - board.width * zoom,
        0.0,
      );
      final ty = (board.height / 2 - target.center.dy * zoom).clamp(
        board.height - board.height * zoom,
        0.0,
      );
      matrix = Matrix4.diagonal3Values(zoom, zoom, 1)..setTranslationRaw(tx, ty, 0);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _viewer.value = matrix;
    });
  }

  /// [local] is in the drawn picture's own coordinates: the detector sits inside the
  /// viewer's transform, so zoom and pan are already undone.
  void _tap(Offset local, double scale, List<Region> regions) {
    final hit = regionAt(local, scale, regions);
    if (hit != null) {
      final ok = ref.read(playSessionProvider(widget.args).notifier).answerRegion(hit.id);
      playFeedback(ref, ok, at: context);
      setState(() {
        _flashRegion = hit.id;
        _flashCorrect = ok;
      });
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _flashRegion = null);
      });
      return;
    }
    ref.read(playSessionProvider(widget.args).notifier);
    playFeedback(ref, null);
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final c = context.colors;
    final image = ref.watch(playSessionProvider(args).select((s) => s.doc?.image));
    final regions = ref.watch(
      playSessionProvider(args).select((s) => s.doc?.regions ?? const <Region>[]),
    );
    final items = ref.watch(playSessionProvider(args).select((s) => s.items));
    final openIds = ref.watch(playSessionProvider(args).select((s) => s.openItemIds));
    final answered = ref.watch(
      playSessionProvider(args).select(
        (s) =>
            s.answers.map((k, v) => MapEntry(v.payload.toJson()['regionId'] as String?, v.correct)),
      ),
    );
    final url = ref.mediaUrl(args, image?.mediaId);
    final current = openIds.isEmpty ? null : items.firstWhere((i) => i.id == openIds.first);
    final w = image?.width ?? 1000;
    final h = image?.height ?? 1000;
    return Column(
      children: [
        PromptBanner(item: current, index: items.length - openIds.length, total: items.length),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final board = constraints.biggest;
                final scale = math.min(board.width / w, board.height / h);
                final displayed = Size(w * scale, h * scale);
                _frame(board, displayed, scale, regions);
                return WithMediaCredit(
                  credit: ref.mediaCredit(args, image?.mediaId),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(LammaRadius.md),
                    child: InteractiveViewer(
                      transformationController: _viewer,
                      maxScale: 5,
                      child: SizedBox.fromSize(
                        size: board,
                        child: Center(
                          child: SizedBox.fromSize(
                            size: displayed,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTapUp: (d) => _tap(d.localPosition, scale, regions),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (url != null)
                                    NetPicture(url, fit: BoxFit.fill)
                                  else
                                    ColoredBox(
                                      color: c.surfaceRaised,
                                      child: const Center(child: LammaEmoji('🖼️', size: 60)),
                                    ),
                                  // Never takes a tap: the button of a picture that did not
                                  // load lies under it.
                                  IgnorePointer(
                                    child: CustomPaint(
                                      painter: _RegionsPainter(
                                        regions: regions,
                                        scale: scale,
                                        answered: answered,
                                        flashId: _flashRegion,
                                        flashCorrect: _flashCorrect,
                                        correct: c.correct,
                                        wrong: c.wrong,
                                        outline: c.saffron.withValues(alpha: 0.35),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.sm),
      ],
    );
  }
}

/// Region shape → Path in image pixels.
Path? regionPath(RegionShape? s) {
  if (s == null) return null;
  switch (s.type) {
    case 'rect':
      return Path()..addRect(Rect.fromLTWH(s.x ?? 0, s.y ?? 0, s.w ?? 0, s.h ?? 0));
    case 'circle':
      return Path()..addOval(Rect.fromCircle(center: Offset(s.x ?? 0, s.y ?? 0), radius: s.r ?? 0));
    case 'polygon':
      final pts = s.points;
      if (pts == null || pts.length < 3) return null;
      final p = Path()..moveTo(pts.first[0], pts.first[1]);
      for (final pt in pts.skip(1)) {
        p.lineTo(pt[0], pt[1]);
      }
      return p..close();
    default:
      return null;
  }
}

/// The region under [local], a point of the picture drawn at [scale]; the last drawn wins.
Region? regionAt(Offset local, double scale, List<Region> regions) {
  final px = Offset(local.dx / scale, local.dy / scale);
  for (final r in regions.reversed) {
    if (regionPath(r.shape)?.contains(px) ?? false) return r;
  }
  return null;
}

/// The picture of a live "tap the picture" question: as wide as it is given, one tap picks a
/// region, and the picked one stays marked.
class PictureTapArea extends StatelessWidget {
  const PictureTapArea({
    required this.link,
    required this.image,
    required this.regions,
    required this.picked,
    required this.onPick,
    super.key,
    this.credit,
  });

  /// A `pictureLink`.
  final String link;
  final ImageBase image;
  final List<Region> regions;
  final String? picked;

  /// Null while the answer cannot change.
  final ValueChanged<String>? onPick;
  final String? credit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final w = image.width ?? 1000;
    final h = image.height ?? 1000;
    return WithMediaCredit(
      credit: credit,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LammaRadius.md),
        child: AspectRatio(
          aspectRatio: w / h,
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = box.maxWidth / w;
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: onPick == null
                    ? null
                    : (d) {
                        final hit = regionAt(d.localPosition, scale, regions);
                        if (hit != null) onPick!(hit.id);
                      },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    NetPicture(link, fit: BoxFit.fill),
                    IgnorePointer(
                      child: CustomPaint(
                        painter: _RegionsPainter(
                          regions: regions,
                          scale: scale,
                          answered: const {},
                          flashId: picked,
                          flashCorrect: picked == null ? null : true,
                          // Chosen, not judged: the brand colour, never the green of a right one.
                          correct: c.saffron,
                          wrong: c.wrong,
                          outline: c.saffron.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RegionsPainter extends CustomPainter {
  _RegionsPainter({
    required this.regions,
    required this.scale,
    required this.answered,
    required this.flashId,
    required this.flashCorrect,
    required this.correct,
    required this.wrong,
    required this.outline,
  });

  final List<Region> regions;
  final double scale;
  final Map<String?, bool?> answered;
  final String? flashId;
  final bool? flashCorrect;
  final Color correct;
  final Color wrong;
  final Color outline;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(scale);
    for (final r in regions) {
      final path = regionPath(r.shape);
      if (path == null) continue;
      final state = answered.containsKey(r.id) ? answered[r.id] : null;
      final isFlash = r.id == flashId;
      Color? fill;
      if (state == true || (isFlash && flashCorrect == true)) {
        fill = correct.withValues(alpha: 0.45);
      }
      if (state == false || (isFlash && flashCorrect == false)) {
        fill = wrong.withValues(alpha: 0.45);
      }
      if (fill != null) canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(
        path,
        Paint()
          ..color = fill == null ? outline : fill.withValues(alpha: 1)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 / scale,
      );
    }
  }

  @override
  bool shouldRepaint(_RegionsPainter old) =>
      old.answered != answered || old.flashId != flashId || old.scale != scale;
}
