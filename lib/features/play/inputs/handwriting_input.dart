import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/sparkle_burst.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/recognition_repository.dart';
import 'voice_input.dart' show CandidateCheck;

/// On-device recognition through the iOS Vision channel (AppDelegate.swift).
/// Returns null when the device cannot read this language, so the caller
/// falls back to the server.
class DeviceHandwriting {
  static const _channel = MethodChannel('app.lamma/handwriting');

  /// Vision language codes per content language.
  static List<String> languagesFor(String lang) =>
      lang.startsWith('ar') ? const ['ar-SA', 'ars-SA'] : const ['en-US'];

  static Future<List<({String text, double confidence})>?> recognize(
    Uint8List png,
    String lang,
  ) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('recognize', {
        'png': png,
        'languages': languagesFor(lang),
      });
      return [
        for (final m in raw ?? const <Map<Object?, Object?>>[])
          (text: '${m['text'] ?? ''}', confidence: (m['confidence'] as num?)?.toDouble() ?? 0),
      ];
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// Writes an answer with a finger. Vision on the device first; when it cannot
/// read the language, or its best guess is unsure and misses, the drawing goes
/// to `POST /recognition/handwriting`. Returns true on a hit.
Future<bool> showHandwritingInput(
  BuildContext context, {
  required String lang,
  required CandidateCheck onCandidate,
  String? quizId,
}) async {
  final hit = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    // Downward strokes would otherwise drag the sheet closed.
    enableDrag: false,
    builder: (_) => _HandwritingSheet(lang: lang, onCandidate: onCandidate, quizId: quizId),
  );
  return hit ?? false;
}

class _HandwritingSheet extends ConsumerStatefulWidget {
  const _HandwritingSheet({required this.lang, required this.onCandidate, this.quizId});

  final String lang;
  final CandidateCheck onCandidate;
  final String? quizId;

  @override
  ConsumerState<_HandwritingSheet> createState() => _HandwritingSheetState();
}

class _HandwritingSheetState extends ConsumerState<_HandwritingSheet> {
  /// Below this the on-device guess is not trusted on its own.
  static const _sureEnough = 0.5;

  final _strokes = <List<Offset>>[];
  Size _padSize = Size.zero;
  bool _reading = false;
  String? _read;
  bool _unavailable = false;

  Future<Uint8List> _renderPng() async {
    const scale = 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..drawRect(Offset.zero & _padSize, Paint()..color = const Color(0xFFFFFFFF));
    _paintStrokes(canvas, _strokes, const Color(0xFF000000), 6);
    final image = await recorder.endRecording().toImage(
      (_padSize.width * scale).round(),
      (_padSize.height * scale).round(),
    );
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  }

  Future<void> _check() async {
    if (_strokes.isEmpty) return;
    setState(() {
      _reading = true;
      _read = null;
      _unavailable = false;
    });
    final png = await _renderPng();
    final device = await DeviceHandwriting.recognize(png, widget.lang);
    if (!mounted) return;
    if (device != null && _tryCandidates([for (final c in device) c.text])) return;
    final unsure = device == null || device.isEmpty || device.first.confidence < _sureEnough;
    if (unsure) {
      try {
        final r = await ref
            .read(recognitionRepositoryProvider)
            .handwriting(
              imageBase64: base64Encode(png),
              mime: 'image/png',
              lang: widget.lang,
              quizId: widget.quizId,
            );
        if (!mounted) return;
        if (_tryCandidates([?r.matchedText, ...r.candidates])) return;
        _showRead(r.candidates.firstOrNull ?? device?.firstOrNull?.text);
        return;
      } on ApiException {
        // Server reading is off (503) or unreachable: keep the device's guess.
        if (!mounted) return;
        if (device == null) {
          setState(() {
            _reading = false;
            _unavailable = true;
          });
          return;
        }
      }
    }
    _showRead(device.firstOrNull?.text);
  }

  bool _tryCandidates(List<String> candidates) {
    for (final text in candidates) {
      if (text.trim().isEmpty) continue;
      if (widget.onCandidate(text) != null) {
        ref.read(hapticsProvider).correct();
        unawaited(ref.read(sfxServiceProvider).play(Sfx.correctShort));
        SparkleBurst.fromWidget(context);
        Navigator.pop(context, true);
        return true;
      }
    }
    return false;
  }

  void _showRead(String? text) {
    if (!mounted) return;
    setState(() {
      _reading = false;
      _read = text ?? '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.md,
          LammaSpace.gutter,
          LammaSpace.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _unavailable
                  ? l10n.featureOff
                  : _read == null
                  ? l10n.handwritingPrompt
                  : (_read!.isEmpty ? l10n.handwritingNothing : l10n.handwritingRead(_read!)),
              textAlign: TextAlign.center,
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: 10),
            AspectRatio(
              aspectRatio: 2.2,
              child: LayoutBuilder(
                builder: (context, box) {
                  _padSize = box.biggest;
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(LammaRadius.md),
                    child: GestureDetector(
                      key: const ValueKey('handwriting-pad'),
                      onPanStart: (d) => setState(() => _strokes.add([d.localPosition])),
                      onPanUpdate: (d) => setState(() => _strokes.last.add(d.localPosition)),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _InkPainter(
                            strokes: _strokes,
                            ink: c.textPrimary,
                            paper: c.surfaceRaised,
                          ),
                          size: box.biggest,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: LammaSpace.md),
            Row(
              children: [
                IconButton.filledTonal(
                  tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                  onPressed: _strokes.isEmpty || _reading
                      ? null
                      : () => setState(() {
                          _strokes.clear();
                          _read = null;
                        }),
                  icon: const Icon(LammaIcons.delete),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  onPressed: _strokes.isEmpty || _reading
                      ? null
                      : () => setState(() => _strokes.removeLast()),
                  icon: const Icon(LammaIcons.undo),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LammaButton(
                    label: l10n.ok,
                    loading: _reading,
                    onPressed: _strokes.isEmpty || _reading ? null : _check,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

void _paintStrokes(Canvas canvas, List<List<Offset>> strokes, Color color, double width) {
  final paint = Paint()
    ..color = color
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final s in strokes) {
    if (s.length == 1) {
      canvas.drawCircle(s.first, width / 2, paint..style = PaintingStyle.fill);
      paint.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(s.first.dx, s.first.dy);
    for (final p in s.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, paint);
  }
}

class _InkPainter extends CustomPainter {
  _InkPainter({required this.strokes, required this.ink, required this.paper});

  final List<List<Offset>> strokes;
  final Color ink;
  final Color paper;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = paper);
    _paintStrokes(canvas, strokes, ink, 5);
  }

  // Strokes grow in place, so always repaint; the pad sits in its own layer.
  @override
  bool shouldRepaint(_InkPainter old) => true;
}
