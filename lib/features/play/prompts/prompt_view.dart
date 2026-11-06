import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';

/// Renders an item's prompt: text, zoomable image, audio with replay, host
/// voice (text only after the first play) or a big emoji.
class PromptView extends StatelessWidget {
  const PromptView({
    required this.prompt,
    super.key,
    this.mediaUrl,
    this.compact = false,
    this.direction,
  });

  final ItemPrompt prompt;
  final String? mediaUrl;
  final bool compact;
  final TextDirection? direction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final textStyle = (compact ? LammaType.titleMd : LammaType.displaySm).copyWith(
      color: c.textPrimary,
    );
    final text = prompt.text;
    switch (prompt.kind) {
      case PromptKind.image:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ZoomableImage(url: mediaUrl, height: compact ? 140 : 220),
            if (text != null && text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(text, style: textStyle, textAlign: TextAlign.center, textDirection: direction),
            ],
          ],
        );
      case PromptKind.audio:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AudioPrompt(url: mediaUrl, durationMs: prompt.durationMs),
            if (text != null && text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(text, style: textStyle, textAlign: TextAlign.center, textDirection: direction),
            ],
          ],
        );
      case PromptKind.tts:
        return TtsPrompt(text: text ?? '', url: mediaUrl, style: textStyle, direction: direction);
      case PromptKind.emoji:
        return Text(
          text ?? '',
          style: TextStyle(fontSize: compact ? 36 : 64),
          textAlign: TextAlign.center,
        );
      case PromptKind.text:
      case PromptKind.video:
      case PromptKind.unknown:
        return Text(
          text ?? '',
          style: textStyle,
          textAlign: compact ? TextAlign.start : TextAlign.center,
          textDirection: direction,
        );
    }
  }
}

class ZoomableImage extends StatelessWidget {
  const ZoomableImage({required this.url, super.key, this.height = 220});

  final String? url;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    if (url == null) {
      return Container(
        height: height,
        decoration: ShapeDecoration(
          color: c.surfaceRaised,
          shape: LammaShape.squircle(LammaRadius.md),
        ),
        alignment: Alignment.center,
        child: const Text('🖼️', style: TextStyle(fontSize: 40)),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(LammaRadius.md),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: CachedNetworkImage(
            imageUrl: url!,
            fit: BoxFit.contain,
            placeholder: (_, _) => ColoredBox(color: c.surfaceRaised),
            errorWidget: (_, _, _) => ColoredBox(
              color: c.surfaceRaised,
              child: const Center(child: Text('🖼️')),
            ),
          ),
        ),
      ),
    );
  }
}

/// One audio clip (≤ 15 s) with a play/replay button and progress.
class AudioPrompt extends StatefulWidget {
  const AudioPrompt({
    required this.url,
    super.key,
    this.durationMs,
    this.autoplay = true,
    this.onFirstPlayed,
  });

  final String? url;
  final int? durationMs;
  final bool autoplay;
  final VoidCallback? onFirstPlayed;

  @override
  State<AudioPrompt> createState() => _AudioPromptState();
}

class _AudioPromptState extends State<AudioPrompt> {
  final _player = AudioPlayer();
  bool _playedOnce = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final url = widget.url;
    if (url == null) return;
    try {
      await _player.setUrl(url);
      _ready = true;
      _player.playerStateStream.listen((s) {
        if (s.processingState == ProcessingState.completed && !_playedOnce) {
          _playedOnce = true;
          widget.onFirstPlayed?.call();
          if (mounted) setState(() {});
        }
      });
      if (widget.autoplay) await _player.play();
      if (mounted) setState(() {});
    } catch (_) {
      // Missing audio is a normal state: the replay button stays disabled.
    }
  }

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return StreamBuilder<PlayerState>(
      stream: _player.playerStateStream,
      builder: (context, snap) {
        final playing = snap.data?.playing ?? false;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Squishy(
              onTap: _ready ? () => _player.seek(Duration.zero).then((_) => _player.play()) : null,
              child: Container(
                width: 56,
                height: 56,
                decoration: ShapeDecoration(
                  color: _ready ? c.saffron : c.surfaceRaised,
                  shape: const CircleBorder(),
                ),
                child: Icon(
                  playing ? Icons.graphic_eq_rounded : Icons.replay_rounded,
                  color: c.onSaffron,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 140,
              child: StreamBuilder<Duration>(
                stream: _player.positionStream,
                builder: (context, pos) {
                  final total = _player.duration?.inMilliseconds ?? widget.durationMs ?? 1;
                  final v = ((pos.data?.inMilliseconds ?? 0) / total).clamp(0.0, 1.0);
                  return ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      color: c.saffron,
                      backgroundColor: c.outline,
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Host-voiced prompt: the text appears only after the audio played once
/// (or after a short delay when there is no audio).
class TtsPrompt extends StatefulWidget {
  const TtsPrompt({
    required this.text,
    required this.url,
    required this.style,
    super.key,
    this.direction,
  });

  final String text;
  final String? url;
  final TextStyle style;
  final TextDirection? direction;

  @override
  State<TtsPrompt> createState() => _TtsPromptState();
}

class _TtsPromptState extends State<TtsPrompt> {
  bool _revealed = false;

  @override
  void initState() {
    super.initState();
    if (widget.url == null) {
      Future<void>.delayed(const Duration(milliseconds: 1500), () {
        if (mounted) setState(() => _revealed = true);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎙️', style: TextStyle(fontSize: 28)),
            const SizedBox(width: 8),
            if (widget.url != null)
              AudioPrompt(url: widget.url, onFirstPlayed: () => setState(() => _revealed = true)),
          ],
        ),
        const SizedBox(height: 10),
        AnimatedSwitcher(
          duration: Motion.base,
          child: _revealed
              ? Text(
                  widget.text,
                  key: const ValueKey('t'),
                  style: widget.style,
                  textAlign: TextAlign.center,
                  textDirection: widget.direction,
                )
              : Text('• • •', key: const ValueKey('d'), style: widget.style),
        ),
      ],
    );
  }
}
