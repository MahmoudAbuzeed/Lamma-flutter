import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/avatar_crop.dart';

/// The picture an avatar upload sends: a square the server only has to shrink.
const int avatarUploadSize = 512;

/// Lets the player place [source] inside the round frame. Answers the framed
/// square as PNG bytes, or null when they back out.
Future<Uint8List?> showAvatarCrop(BuildContext context, Uint8List source) {
  return Navigator.of(context, rootNavigator: true).push<Uint8List>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => AvatarCropScreen(source: source)),
  );
}

/// Draws [crop] of [image] into a [size] × [size] PNG, over [background]: a
/// picture with see-through parts (a sticker, a logo) would otherwise let the
/// avatar's letter show through it.
Future<Uint8List> renderAvatarCrop(
  ui.Image image,
  CropSquare crop, {
  required Color background,
  int size = avatarUploadSize,
}) async {
  final recorder = ui.PictureRecorder();
  final frame = Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble());
  Canvas(recorder)
    ..drawRect(frame, Paint()..color = background.withValues(alpha: 1))
    ..drawImageRect(
      image,
      Rect.fromLTWH(crop.left, crop.top, crop.side, crop.side),
      frame,
      Paint()..filterQuality = FilterQuality.high,
    );
  final picture = recorder.endRecording();
  final out = await picture.toImage(size, size);
  picture.dispose();
  try {
    final data = await out.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    out.dispose();
  }
}

/// A full screen rather than a sheet: a sheet's drag-to-dismiss would fight
/// the pan.
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({required this.source, super.key});

  final Uint8List source;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final _transform = TransformationController();
  ui.Image? _image;
  bool _unreadable = false;
  bool _busy = false;
  double? _viewport;

  @override
  void initState() {
    super.initState();
    unawaited(_decode());
  }

  Future<void> _decode() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.source);
      final frame = await codec.getNextFrame();
      codec.dispose();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _image = frame.image);
    } on Object {
      if (mounted) setState(() => _unreadable = true);
    }
  }

  @override
  void dispose() {
    _transform.dispose();
    _image?.dispose();
    super.dispose();
  }

  /// Centres the picture for a frame of this width. Runs before the viewer is
  /// built the first time; a later change of width waits for the frame to end,
  /// because the viewer is listening by then.
  void _frame(ui.Image image, double viewport) {
    if (_viewport == viewport) return;
    final first = _viewport == null;
    _viewport = viewport;
    final start = avatarCropStart(
      imageWidth: image.width.toDouble(),
      imageHeight: image.height.toDouble(),
      viewport: viewport,
    );
    final matrix = Matrix4.translationValues(start.dx, start.dy, 0);
    if (first) {
      _transform.value = matrix;
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _transform.value = matrix;
      });
    }
  }

  Future<void> _use() async {
    final image = _image;
    final viewport = _viewport;
    if (image == null || viewport == null || _busy) return;
    final background = context.colors.surface;
    setState(() => _busy = true);
    final shift = _transform.value.getTranslation();
    final crop = avatarCropSquare(
      imageWidth: image.width.toDouble(),
      imageHeight: image.height.toDouble(),
      viewport: viewport,
      zoom: _transform.value.getMaxScaleOnAxis(),
      dx: shift.x,
      dy: shift.y,
    );
    try {
      final bytes = await renderAvatarCrop(image, crop, background: background);
      if (mounted) Navigator.of(context).pop(bytes);
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _unreadable = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final image = _image;
    return LammaScaffold(
      appBar: LammaAppBar(title: l10n.cropTitle),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(LammaSpace.xl, 0, LammaSpace.xl, LammaSpace.xl),
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: _unreadable
                      ? EmptyState(mood: MascotMood.sleepy, title: l10n.photoUnreadable)
                      : image == null
                      ? const CircularProgressIndicator()
                      : AspectRatio(
                          aspectRatio: 1,
                          child: LayoutBuilder(
                            builder: (context, box) {
                              final viewport = box.biggest.shortestSide;
                              _frame(image, viewport);
                              final cover = avatarCoverScale(
                                imageWidth: image.width.toDouble(),
                                imageHeight: image.height.toDouble(),
                                viewport: viewport,
                              );
                              return ClipRRect(
                                borderRadius: BorderRadius.circular(LammaRadius.md),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    InteractiveViewer(
                                      transformationController: _transform,
                                      constrained: false,
                                      minScale: 1,
                                      maxScale: avatarMaxZoom,
                                      child: RawImage(
                                        image: image,
                                        width: image.width * cover,
                                        height: image.height * cover,
                                        fit: BoxFit.fill,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                    IgnorePointer(
                                      child: CustomPaint(
                                        painter: _FramePainter(
                                          scrim: c.canvas.withValues(alpha: 0.72),
                                          ring: c.hairline,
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
              ),
              const SizedBox(height: LammaSpace.lg),
              Text(
                l10n.cropHint,
                style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.lg),
              LammaButton(
                label: l10n.usePhoto,
                loading: _busy,
                onPressed: image == null || _unreadable || _busy ? null : _use,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dims everything outside the circle the avatar will show.
class _FramePainter extends CustomPainter {
  const _FramePainter({required this.scrim, required this.ring});

  final Color scrim;
  final Color ring;

  @override
  void paint(Canvas canvas, Size size) {
    final frame = Offset.zero & size;
    final circle = Rect.fromCircle(center: frame.center, radius: size.shortestSide / 2);
    canvas
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(frame)
          ..addOval(circle),
        Paint()..color = scrim,
      )
      ..drawOval(
        circle.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ring,
      );
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.scrim != scrim || old.ring != ring;
}
