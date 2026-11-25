import 'package:flutter/material.dart';

import '../motion/motion_scale.dart';
import 'emoji_art_index.dart';

/// Content artwork for an emoji: the bundled 3D image when there is one, the platform glyph
/// otherwise (a flag, or an icon the server started sending after this build). An emoji with a
/// bundled loop plays it when the motion scale allows decoration, and holds the still otherwise.
class LammaEmoji extends StatelessWidget {
  const LammaEmoji(this.emoji, {super.key, this.size = 24});

  final String emoji;
  final double size;

  /// Asset key: hex code points joined by '-', variation selectors dropped.
  static String keyOf(String emoji) =>
      emoji.runes.where((r) => r != 0xFE0F).map((r) => r.toRadixString(16)).join('-');

  static bool hasArt(String emoji) => emojiArtKeys.contains(keyOf(emoji));

  static bool isAnimated(String emoji) => emojiAnimatedKeys.contains(keyOf(emoji));

  @override
  Widget build(BuildContext context) {
    final key = keyOf(emoji);
    if (emojiArtKeys.contains(key)) {
      final loop = emojiAnimatedKeys.contains(key) && context.motion.decor;
      return Image.asset(
        loop ? 'assets/emoji/animated/$key.png' : 'assets/emoji/$key.png',
        width: size,
        height: size,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
        excludeFromSemantics: true,
      );
    }
    return SizedBox.square(
      dimension: size,
      child: FittedBox(
        child: ExcludeSemantics(
          child: Text(emoji, style: const TextStyle(fontSize: 48, height: 1.15)),
        ),
      ),
    );
  }
}

/// Text that may carry emoji ("⏱️ 60s", a rule tag, a server-written title): every emoji with
/// bundled art is drawn as its image at the size of the surrounding text, the rest stays text.
class EmojiText extends StatelessWidget {
  const EmojiText(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.textDirection,
    this.emojiScale = 1.2,
  });

  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final TextDirection? textDirection;

  /// Image height relative to the font size.
  final double emojiScale;

  /// One emoji: a flag pair, a keycap, or a pictograph with optional ZWJ joins.
  static final RegExp pattern = RegExp(
    r'(?:[\u{1F1E6}-\u{1F1FF}]{2}'
    r'|[0-9#*]\uFE0F?\u20E3'
    r'|[\u{1F300}-\u{1FAFF}\u2600-\u27BF\u2B50\u2B55\u231A-\u23FF]\uFE0F?'
    r'(?:\u200D[\u{1F300}-\u{1FAFF}\u2600-\u27BF]\uFE0F?)*)',
    unicode: true,
  );

  /// Whether [text] holds an emoji that [EmojiText] would draw as an image.
  static bool hasArtIn(String text) =>
      pattern.allMatches(text).any((m) => LammaEmoji.hasArt(m.group(0)!));

  @override
  Widget build(BuildContext context) {
    // Most strings carry no emoji: stay a plain Text, which is also what finders expect.
    if (!hasArtIn(data)) {
      return Text(
        data,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        textDirection: textDirection,
      );
    }
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final size = MediaQuery.textScalerOf(context).scale(effective.fontSize ?? 14) * emojiScale;
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in pattern.allMatches(data)) {
      final emoji = match.group(0)!;
      if (!LammaEmoji.hasArt(emoji)) continue;
      if (match.start > cursor) spans.add(TextSpan(text: data.substring(cursor, match.start)));
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: LammaEmoji(emoji, size: size),
        ),
      );
      cursor = match.end;
    }
    if (cursor < data.length) spans.add(TextSpan(text: data.substring(cursor)));
    return Text.rich(
      TextSpan(children: spans),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      textDirection: textDirection,
    );
  }
}
