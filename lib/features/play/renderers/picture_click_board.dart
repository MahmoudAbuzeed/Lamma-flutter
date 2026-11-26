import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/media_credit.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';

/// PICTURE_CLICK: pinch-zoom image with hotspots; the current prompt is
/// answered by tapping a region. Hit-testing runs in image pixels.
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

  @override
  void dispose() {
    _viewer.dispose();
    super.dispose();
  }

  void _tap(TapUpDetails d, Size displayed, double scale, List<Region> regions) {
    // Scene coordinates account for the viewer's zoom/pan.
    final scene = _viewer.toScene(d.localPosition);
    final px = Offset(scene.dx / scale, scene.dy / scale);
    for (final r in regions.reversed) {
      final path = regionPath(r.shape);
      if (path != null && path.contains(px)) {
        final ok = ref.read(playSessionProvider(widget.args).notifier).answerRegion(r.id);
        playFeedback(ref, ok, at: context);
        setState(() {
          _flashRegion = r.id;
          _flashCorrect = ok;
        });
        Future<void>.delayed(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => _flashRegion = null);
        });
        return;
      }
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
                final scale = (constraints.maxWidth / w).clamp(0.0, constraints.maxHeight / h);
                final displayed = Size(w * scale, h * scale);
                return Center(
                  child: WithMediaCredit(
                    credit: ref.mediaCredit(args, image?.mediaId),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(LammaRadius.md),
                      child: SizedBox(
                        width: displayed.width,
                        height: displayed.height,
                        child: InteractiveViewer(
                          transformationController: _viewer,
                          maxScale: 5,
                          child: GestureDetector(
                            onTapUp: (d) => _tap(d, displayed, scale, regions),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                if (url != null)
                                  CachedNetworkImage(imageUrl: url, fit: BoxFit.fill)
                                else
                                  ColoredBox(
                                    color: c.surfaceRaised,
                                    child: const Center(child: LammaEmoji('🖼️', size: 60)),
                                  ),
                                CustomPaint(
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
                              ],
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
