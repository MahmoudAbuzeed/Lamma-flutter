import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/lamma_emoji.dart';
import '../../../shared/widgets/media_credit.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';

/// Renders an item's prompt: text, zoomable image, audio with replay, host
/// voice (text only after the first play) or a big emoji.
class PromptView extends StatelessWidget {
  const PromptView({
    required this.prompt,
    super.key,
    this.mediaUrl,
    this.mediaCredit,
    this.compact = false,
    this.dense = false,
    this.direction,
    this.mediaHeight,
  });

  final ItemPrompt prompt;
  final String? mediaUrl;

  /// The credit the picture's licence asks for (`PreloadEntry.attribution`).
  final String? mediaCredit;
  final bool compact;

  /// One fixed-height list row (CLASSIC): media shrinks to a thumbnail or a
  /// small play button and text stops at two lines.
  final bool dense;
  final TextDirection? direction;

  /// The picture's height when the layout sets it (a card that makes room for the keyboard).
  final double? mediaHeight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final textStyle = (compact ? LammaType.titleMd : LammaType.displaySm).copyWith(
      color: c.textPrimary,
    );
    final text = prompt.text;
    if (dense) return _dense(context, text);
    switch (prompt.kind) {
      case PromptKind.image:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ZoomableImage(
              url: mediaUrl,
              height: mediaHeight ?? (compact ? 140 : 220),
              credit: mediaCredit,
            ),
            if (text != null && text.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.sm),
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
              const SizedBox(height: LammaSpace.sm),
              Text(text, style: textStyle, textAlign: TextAlign.center, textDirection: direction),
            ],
          ],
        );
      case PromptKind.tts:
        return TtsPrompt(text: text ?? '', url: mediaUrl, style: textStyle, direction: direction);
      case PromptKind.emoji:
        return EmojiText(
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

  Widget _dense(BuildContext context, String? text) {
    final style = LammaType.labelLg.copyWith(color: context.colors.textPrimary);
    Widget label(int lines) => Text(
      text ?? '',
      style: style,
      maxLines: lines,
      overflow: TextOverflow.ellipsis,
      textDirection: direction,
    );
    final hasText = text != null && text.isNotEmpty;
    Widget beside(Widget media) => Row(
      children: [
        Flexible(child: media),
        if (hasText) ...[const SizedBox(width: LammaSpace.sm), Expanded(child: label(2))],
      ],
    );
    return switch (prompt.kind) {
      PromptKind.image => beside(
        SizedBox(width: 64, child: ZoomableImage(url: mediaUrl, height: 44, iconSize: 20)),
      ),
      PromptKind.audio => beside(
        AudioPrompt(url: mediaUrl, durationMs: prompt.durationMs, dense: true),
      ),
      PromptKind.tts => beside(AudioPrompt(url: mediaUrl, dense: true)),
      PromptKind.emoji => EmojiText(text ?? '', style: const TextStyle(fontSize: 28), maxLines: 1),
      _ => label(2),
    };
  }
}

class ZoomableImage extends StatelessWidget {
  const ZoomableImage({
    required this.url,
    super.key,
    this.height = 220,
    this.iconSize = 40,
    this.credit,
  });

  final String? url;
  final double height;
  final double iconSize;

  /// Shown in the corner, outside the zoom, so it stays readable.
  final String? credit;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final placeholder = Center(child: LammaEmoji('🖼️', size: iconSize));
    // The image is letterboxed (contain) inside the panel, so the panel carries the
    // rounded shape: clipping the image alone would leave square corners whenever
    // its aspect ratio differs from the box.
    return Container(
      height: height,
      width: double.infinity,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: c.surfaceRaised,
        shape: LammaShape.squircle(LammaRadius.md),
      ),
      child: url == null
          ? placeholder
          : WithMediaCredit(
              credit: credit,
              fill: true,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: CachedNetworkImage(
                  imageUrl: url!,
                  fit: BoxFit.contain,
                  placeholder: (_, _) => const SizedBox.expand(),
                  errorWidget: (_, _, _) => placeholder,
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
    this.dense = false,
  });

  final String? url;
  final int? durationMs;
  final bool autoplay;
  final VoidCallback? onFirstPlayed;

  /// A 40 pt button and a bar that shrinks to the space left.
  final bool dense;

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
                width: widget.dense ? 40 : 56,
                height: widget.dense ? 40 : 56,
                decoration: ShapeDecoration(
                  color: _ready ? c.saffron : c.surfaceRaised,
                  shape: const CircleBorder(),
                ),
                child: Icon(
                  playing ? LammaIcons.waveform : LammaIcons.replay,
                  color: c.onSaffron,
                  size: widget.dense ? 22 : 28,
                ),
              ),
            ),
            SizedBox(width: widget.dense ? 8 : 12),
            Flexible(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.dense ? 72 : 140),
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
            const LammaEmoji('🎙️', size: 34),
            const SizedBox(width: LammaSpace.sm),
            if (widget.url != null)
              Flexible(
                child: AudioPrompt(
                  url: widget.url,
                  onFirstPlayed: () => setState(() => _revealed = true),
                ),
              ),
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
