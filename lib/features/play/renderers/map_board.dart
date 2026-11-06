import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_drawing/path_drawing.dart';
import 'package:xml/xml.dart';

import '../../../core/media/media_url.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../discover/data/discover_repository.dart';
import '../../discover/domain/discover.dart';
import '../../quiz/domain/quiz_document.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../inputs/discrete_inputs.dart';
import 'common.dart';

/// MAP: the SVG is parsed into paths keyed by element id and hit-tested with
/// `Path.contains`. Without an SVG (local dev has no media storage) the
/// regions render as a chip list so the format stays playable.
class MapBoard extends ConsumerStatefulWidget {
  const MapBoard({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<MapBoard> createState() => _MapBoardState();
}

class _MapBoardState extends ConsumerState<MapBoard> {
  final _viewer = TransformationController();
  Future<_ParsedSvg?>? _svg;

  @override
  void dispose() {
    _viewer.dispose();
    super.dispose();
  }

  /// The bundled `assets/maps/<slug>.svg` first (built by tool/maps), then the
  /// server's copy; null leaves the region-chip fallback.
  Future<_ParsedSvg?> _loadSvg(MapAsset asset) async {
    try {
      final bundled = await rootBundle.loadString('assets/maps/${asset.slug}.svg');
      final parsed = _ParsedSvg.parse(bundled);
      if (parsed != null) return parsed;
    } catch (_) {
      // Not bundled: try the server.
    }
    final resolved = resolveMediaUrl(asset.svgUrl);
    if (resolved == null) return null;
    try {
      final res = await ref.read(apiClientProvider).bare.get<String>(resolved);
      return _ParsedSvg.parse(res.data ?? '');
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final c = context.colors;
    final mapId = ref.watch(playSessionProvider(args).select((s) => s.doc?.mapAssetId));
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
    final current = openIds.isEmpty ? null : items.firstWhere((i) => i.id == openIds.first);
    final asset = mapId == null ? null : ref.watch(mapAssetProvider(mapId)).value;
    final arabic = ref.watch(localeControllerProvider).isArabic;
    if (asset != null) _svg ??= _loadSvg(asset);
    final notifier = ref.read(playSessionProvider(args).notifier);
    final pointMap = current?.input.kind.wire == 'point_map';

    String nameOf(Region r) {
      final meta = asset?.regions?[r.svgId ?? r.id];
      if (meta is Map) {
        return (arabic ? meta['nameAr'] : meta['nameEn'])?.toString() ?? r.label ?? r.id;
      }
      return r.label ?? r.id;
    }

    return Column(
      children: [
        PromptBanner(item: current, index: items.length - openIds.length, total: items.length),
        if (pointMap)
          const Expanded(child: InputComingSoon(label: '📍'))
        else
          Expanded(
            child: FutureBuilder<_ParsedSvg?>(
              future: _svg,
              builder: (context, snap) {
                final svg = snap.data;
                if (svg == null) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(LammaSpace.gutter),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (i, r) in regions.indexed)
                          StaggerIn(
                            index: i,
                            child: _RegionChip(
                              label: nameOf(r),
                              state: answered.containsKey(r.id) ? answered[r.id] : null,
                              onTap: answered.containsKey(r.id)
                                  ? null
                                  : () => playFeedback(ref, notifier.answerRegion(r.id)),
                            ),
                          ),
                      ],
                    ),
                  );
                }
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final scale = (constraints.maxWidth / svg.viewBox.width).clamp(
                        0.0,
                        constraints.maxHeight / svg.viewBox.height,
                      );
                      return Center(
                        child: SizedBox(
                          width: svg.viewBox.width * scale,
                          height: svg.viewBox.height * scale,
                          child: InteractiveViewer(
                            transformationController: _viewer,
                            maxScale: 6,
                            child: GestureDetector(
                              onTapUp: (d) {
                                final scene = _viewer.toScene(d.localPosition);
                                final p = Offset(
                                  scene.dx / scale + svg.viewBox.left,
                                  scene.dy / scale + svg.viewBox.top,
                                );
                                for (final r in regions) {
                                  final path = svg.paths[r.svgId ?? r.id];
                                  if (path != null && path.contains(p)) {
                                    playFeedback(ref, notifier.answerRegion(r.id));
                                    return;
                                  }
                                }
                              },
                              child: CustomPaint(
                                painter: _MapPainter(
                                  svg: svg,
                                  scale: scale,
                                  regions: regions,
                                  answered: answered,
                                  fill: c.surfaceRaised,
                                  stroke: c.outlineStrong,
                                  correct: c.correct,
                                  wrong: c.wrong,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _RegionChip extends StatelessWidget {
  const _RegionChip({required this.label, required this.state, required this.onTap});

  final String label;
  final bool? state;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final color = state == true ? c.correct : (state == false ? c.wrong : null);
    return Squishy(
      onTap: onTap,
      enabled: onTap != null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: ShapeDecoration(
          color: color?.withValues(alpha: 0.18) ?? c.surface,
          shape: StadiumBorder(side: BorderSide(color: color ?? c.outlineStrong)),
        ),
        child: Text(label, style: LammaType.titleMd.copyWith(color: color ?? c.textPrimary)),
      ),
    );
  }
}

class _ParsedSvg {
  _ParsedSvg(this.viewBox, this.paths);

  final Rect viewBox;
  final Map<String, Path> paths;

  static _ParsedSvg? parse(String xml) {
    try {
      final doc = XmlDocument.parse(xml);
      final root = doc.rootElement;
      final vb = (root.getAttribute('viewBox') ?? '0 0 1000 1000')
          .split(RegExp('[ ,]+'))
          .map(double.parse)
          .toList();
      final paths = <String, Path>{};
      for (final el in root.findAllElements('path')) {
        final id = el.getAttribute('id');
        final d = el.getAttribute('d');
        if (id == null || d == null) continue;
        var path = parseSvgPathData(d);
        final transform = el.getAttribute('transform');
        final m = _parseTransform(transform);
        if (m != null) path = path.transform(m.storage);
        paths[id] = path;
      }
      return _ParsedSvg(Rect.fromLTWH(vb[0], vb[1], vb[2], vb[3]), paths);
    } catch (_) {
      return null;
    }
  }

  static Matrix4? _parseTransform(String? t) {
    if (t == null) return null;
    final m = RegExp(r'translate\(([-\d.]+)[ ,]*([-\d.]*)\)').firstMatch(t);
    if (m != null) {
      return Matrix4.translationValues(
        double.tryParse(m.group(1)!) ?? 0,
        double.tryParse(m.group(2) ?? '') ?? 0,
        0,
      );
    }
    final s = RegExp(r'scale\(([-\d.]+)[ ,]*([-\d.]*)\)').firstMatch(t);
    if (s != null) {
      final sx = double.tryParse(s.group(1)!) ?? 1;
      return Matrix4.diagonal3Values(sx, double.tryParse(s.group(2) ?? '') ?? sx, 1);
    }
    return null;
  }
}

class _MapPainter extends CustomPainter {
  _MapPainter({
    required this.svg,
    required this.scale,
    required this.regions,
    required this.answered,
    required this.fill,
    required this.stroke,
    required this.correct,
    required this.wrong,
  });

  final _ParsedSvg svg;
  final double scale;
  final List<Region> regions;
  final Map<String?, bool?> answered;
  final Color fill;
  final Color stroke;
  final Color correct;
  final Color wrong;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..scale(scale)
      ..translate(-svg.viewBox.left, -svg.viewBox.top);
    final byId = {for (final r in regions) r.svgId ?? r.id: r};
    for (final entry in svg.paths.entries) {
      final r = byId[entry.key];
      final state = r == null ? null : (answered.containsKey(r.id) ? answered[r.id] : null);
      final color = state == true
          ? correct.withValues(alpha: 0.7)
          : (state == false ? wrong.withValues(alpha: 0.6) : fill);
      canvas
        ..drawPath(entry.value, Paint()..color = color)
        ..drawPath(
          entry.value,
          Paint()
            ..color = stroke
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1 / scale,
        );
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.answered != answered || old.scale != scale;
}
