import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';

/// A sticker file on screen: its first picture, and the whole of it once each time [plays]
/// goes up. It never loops, so the picture and its sound end together.
class StickerPicture extends StatefulWidget {
  const StickerPicture({required this.file, super.key, this.plays = 0});

  final File file;
  final int plays;

  @override
  State<StickerPicture> createState() => _StickerPictureState();
}

class _StickerPictureState extends State<StickerPicture> {
  ui.Image? _image;
  Timer? _next;

  /// Goes up with every new showing, so a decode that ends late is dropped.
  int _run = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_show(whole: widget.plays > 0));
  }

  @override
  void didUpdateWidget(StickerPicture old) {
    super.didUpdateWidget(old);
    if (old.file.path != widget.file.path) {
      unawaited(_show(whole: widget.plays != old.plays));
    } else if (old.plays != widget.plays) {
      unawaited(_show(whole: true));
    }
  }

  @override
  void dispose() {
    _run++;
    _next?.cancel();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _show({required bool whole}) async {
    final run = ++_run;
    _next?.cancel();
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(await widget.file.readAsBytes());
      final frames = whole ? codec.frameCount : 1;
      for (var i = 0; i < frames; i++) {
        final frame = await codec.getNextFrame();
        if (!mounted || run != _run) return frame.image.dispose();
        _put(frame.image);
        if (frames == 1) return;
        final shown = Completer<void>();
        _next = Timer(frame.duration, shown.complete);
        await shown.future;
        if (!mounted || run != _run) return;
      }
      // Back to the first picture, as it was before the tap.
      final first = await codec.getNextFrame();
      if (!mounted || run != _run) return first.image.dispose();
      _put(first.image);
    } on Exception {
      // An unreadable file keeps its empty tile.
    } finally {
      codec?.dispose();
    }
  }

  void _put(ui.Image image) {
    final before = _image;
    setState(() => _image = image);
    before?.dispose();
  }

  @override
  Widget build(BuildContext context) => _image == null
      ? ColoredBox(color: context.colors.surfaceRaised)
      : RawImage(image: _image, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
}
