import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../media/data/media_repository.dart';

/// PICTURE_CLICK builder: upload the picture, drag rectangles over the spots
/// players must find, and name each one. Regions are stored in image pixels.
class PictureClickEditor extends ConsumerStatefulWidget {
  const PictureClickEditor({required this.doc, required this.onChanged, super.key});

  final Map<String, dynamic> doc;
  final VoidCallback onChanged;

  @override
  ConsumerState<PictureClickEditor> createState() => _PictureClickEditorState();
}

class _PictureClickEditorState extends ConsumerState<PictureClickEditor> {
  static const _minSide = 12.0;

  String? _url;
  bool _uploading = false;
  Offset? _dragStart;
  Rect? _draft;

  Map<String, dynamic>? get _image => widget.doc['image'] as Map<String, dynamic>?;
  List<dynamic> get _regions => (widget.doc['regions'] as List<dynamic>?) ?? const [];
  List<dynamic> get _items => (widget.doc['items'] as List<dynamic>?) ?? const [];

  @override
  void initState() {
    super.initState();
    _resolveUrl();
  }

  Future<void> _resolveUrl() async {
    final image = _image;
    if (image == null) return;
    final media = (widget.doc['media'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>()
        .where((m) => m['id'] == image['mediaId'])
        .firstOrNull;
    final assetId = media?['assetId'] as String?;
    if (assetId == null) return;
    try {
      final asset = await ref.read(mediaRepositoryProvider).get(assetId);
      if (mounted) setState(() => _url = _urlOf(asset));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  static String? _urlOf(Map<String, dynamic> asset) {
    final urls = asset['urls'] as Map<String, dynamic>?;
    final variants = urls?['variants'] as Map<String, dynamic>? ?? const {};
    return (variants['1600'] ?? variants['800'] ?? urls?['original'] ?? asset['url']) as String?;
  }

  Future<void> _pick() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() => _uploading = true);
    try {
      final bytes = await picked.readAsBytes();
      final asset = await ref
          .read(mediaRepositoryProvider)
          .upload(
            bytes: bytes,
            mime: picked.mimeType ?? (picked.path.endsWith('.png') ? 'image/png' : 'image/jpeg'),
            kind: 'IMAGE',
          );
      final assetId = asset['id'] as String? ?? asset['assetId'] as String;
      final media = (widget.doc['media'] as List<dynamic>?) ?? (widget.doc['media'] = <dynamic>[]);
      const mediaId = 'base';
      media
        ..removeWhere((m) => (m as Map)['id'] == mediaId)
        ..add({'id': mediaId, 'assetId': assetId, 'kind': 'image'});
      widget.doc['image'] = {
        'mediaId': mediaId,
        'width': (asset['width'] as num?)?.toInt() ?? 1200,
        'height': (asset['height'] as num?)?.toInt() ?? 800,
      };
      widget.onChanged();
      setState(() => _url = _urlOf(asset));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _addRegion(Rect rect) async {
    final l10n = context.l10n;
    final ctrl = TextEditingController();
    final label = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Align(
          alignment: AlignmentDirectional.centerStart,
          child: LammaEmoji('📍', size: LammaIconSize.xl),
        ),
        content: TextField(controller: ctrl, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.cancel)),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(l10n.ok)),
        ],
      ),
    );
    ctrl.dispose();
    if (label == null || label.isEmpty) return;
    final id = 'r${DateTime.now().millisecondsSinceEpoch % 1000000}';
    final regions =
        (widget.doc['regions'] as List<dynamic>?) ?? (widget.doc['regions'] = <dynamic>[]);
    final items = (widget.doc['items'] as List<dynamic>?) ?? (widget.doc['items'] = <dynamic>[]);
    regions.add({
      'id': id,
      'label': label,
      'shape': {
        'type': 'rect',
        'x': rect.left.round(),
        'y': rect.top.round(),
        'w': rect.width.round(),
        'h': rect.height.round(),
      },
    });
    items.add({
      'id': 't$id',
      'prompt': {'kind': 'text', 'text': label},
      'input': {'kind': 'tap_region'},
      'regionId': id,
    });
    ref.read(hapticsProvider).correct();
    widget.onChanged();
    setState(() {});
  }

  void _remove(String regionId) {
    (widget.doc['regions'] as List<dynamic>).removeWhere((r) => (r as Map)['id'] == regionId);
    (widget.doc['items'] as List<dynamic>).removeWhere((i) => (i as Map)['regionId'] == regionId);
    widget.onChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final image = _image;
    if (image == null || _url == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Mascot(size: 90, mood: MascotMood.thinking),
            const SizedBox(height: LammaSpace.md),
            LammaButton(
              label: l10n.uploadImage,
              expand: false,
              icon: const Icon(LammaIcons.imageAdd),
              loading: _uploading || (image != null && _url == null),
              onPressed: _uploading ? null : _pick,
            ),
          ],
        ),
      );
    }
    final w = (image['width'] as num).toDouble();
    final h = (image['height'] as num).toDouble();
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.gutter,
        LammaSpace.sm,
        LammaSpace.gutter,
        LammaSpace.xl,
      ),
      children: [
        Text(l10n.hotspotHint, style: LammaType.bodySm.copyWith(color: c.textMuted)),
        const SizedBox(height: LammaSpace.sm),
        // Image space is left-to-right regardless of the UI direction.
        Directionality(
          textDirection: TextDirection.ltr,
          child: LayoutBuilder(
            builder: (context, box) {
              final scale = box.maxWidth / w;
              Offset toImage(Offset p) =>
                  Offset((p.dx / scale).clamp(0, w), (p.dy / scale).clamp(0, h));
              return GestureDetector(
                onPanStart: (d) => setState(() => _dragStart = toImage(d.localPosition)),
                onPanUpdate: (d) =>
                    setState(() => _draft = Rect.fromPoints(_dragStart!, toImage(d.localPosition))),
                onPanEnd: (_) {
                  final rect = _draft;
                  setState(() {
                    _draft = null;
                    _dragStart = null;
                  });
                  if (rect != null && math.min(rect.width, rect.height) >= _minSide) {
                    _addRegion(rect);
                  }
                },
                child: SizedBox(
                  width: box.maxWidth,
                  height: h * scale,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(LammaRadius.sm),
                        child: CachedNetworkImage(imageUrl: _url!, fit: BoxFit.fill),
                      ),
                      CustomPaint(
                        painter: _RegionsPainter(
                          regions: _regions.cast<Map<String, dynamic>>(),
                          draft: _draft,
                          scale: scale,
                          color: c.correct,
                          draftColor: c.saffron,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        for (final r in _regions.cast<Map<String, dynamic>>())
          Padding(
            padding: const EdgeInsets.only(bottom: LammaSpace.sm),
            child: GlowCard(
              padding: const EdgeInsetsDirectional.fromSTEB(
                LammaSpace.md,
                LammaSpace.xs,
                LammaSpace.xs,
                LammaSpace.xs,
              ),
              child: Row(
                children: [
                  const LammaEmoji('📍', size: LammaIconSize.md),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    child: Text(
                      _items
                              .cast<Map<String, dynamic>>()
                              .where((i) => i['regionId'] == r['id'])
                              .map((i) => (i['prompt'] as Map?)?['text'])
                              .firstOrNull
                              ?.toString() ??
                          r['label']?.toString() ??
                          '',
                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    ),
                  ),
                  IconButton(
                    tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                    icon: Icon(LammaIcons.close, size: LammaIconSize.md, color: c.textMuted),
                    onPressed: () => _remove(r['id'] as String),
                  ),
                ],
              ),
            ),
          ),
        TextButton.icon(
          onPressed: _uploading ? null : _pick,
          icon: const Icon(LammaIcons.image),
          label: Text(l10n.uploadImage),
        ),
      ],
    );
  }
}

class _RegionsPainter extends CustomPainter {
  _RegionsPainter({
    required this.regions,
    required this.draft,
    required this.scale,
    required this.color,
    required this.draftColor,
  });

  final List<Map<String, dynamic>> regions;
  final Rect? draft;
  final double scale;
  final Color color;
  final Color draftColor;

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..color = color.withValues(alpha: 0.22);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final r in regions) {
      final s = r['shape'] as Map<String, dynamic>?;
      if (s == null) continue;
      final path = switch (s['type']) {
        'circle' =>
          Path()..addOval(
            Rect.fromCircle(
              center: Offset((s['x'] as num) * scale, (s['y'] as num) * scale),
              radius: (s['r'] as num) * scale,
            ),
          ),
        'polygon' =>
          Path()..addPolygon([
            for (final p in (s['points'] as List<dynamic>).cast<List<dynamic>>())
              Offset((p[0] as num) * scale, (p[1] as num) * scale),
          ], true),
        _ =>
          Path()..addRect(
            Rect.fromLTWH(
              (s['x'] as num) * scale,
              (s['y'] as num) * scale,
              (s['w'] as num) * scale,
              (s['h'] as num) * scale,
            ),
          ),
      };
      canvas
        ..drawPath(path, fill)
        ..drawPath(path, stroke);
    }
    final d = draft;
    if (d != null) {
      canvas.drawRect(
        Rect.fromLTRB(d.left * scale, d.top * scale, d.right * scale, d.bottom * scale),
        Paint()
          ..color = draftColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(_RegionsPainter old) =>
      old.draft != draft || old.regions.length != regions.length || old.scale != scale;
}
