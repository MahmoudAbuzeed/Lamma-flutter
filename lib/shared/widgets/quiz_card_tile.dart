import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../core/l10n/l10n.dart';
import '../../core/router/routes.dart';
import '../../core/theme/theme.dart';
import '../../features/quiz/domain/quiz_card.dart';
import '../../features/quiz/domain/quiz_enums.dart';
import 'glow_card.dart';

/// Gradient per format, used when a quiz has no cover.
List<Color> formatGradient(BuildContext context, QuizFormat f) {
  final c = context.colors;
  // The pale end stays a tint of the format colour so the cover's edge reads against a white
  // card; fading to surfaceRaised made the corner disappear into it.
  List<Color> fade(Color base) => [base, Color.alphaBlend(base.withValues(alpha: 0.35), c.surface)];
  return switch (f) {
    QuizFormat.classic => fade(c.lilac),
    QuizFormat.multipleChoice => fade(c.lagoon),
    QuizFormat.clickable => fade(c.coin),
    QuizFormat.pictureClick => fade(c.coral),
    QuizFormat.map => fade(c.correct),
    QuizFormat.grid => [c.lilac, c.lagoon],
    QuizFormat.orderUp => [c.saffron, c.coral],
    QuizFormat.sortable => [c.lagoon, c.lilac],
    QuizFormat.slideshow => [c.coral, c.lilac],
    QuizFormat.pictureBox => [c.saffron, c.lagoon],
    QuizFormat.unknown => [c.surfaceRaised, c.outlineStrong],
  };
}

/// Cover art: the cover image when there is one, else the format emoji on a
/// gradient.
class QuizCover extends StatelessWidget {
  const QuizCover({
    required this.card,
    super.key,
    this.radius = LammaRadius.md,
    this.emojiSize = 36,
  });

  final QuizCard card;
  final double radius;
  final double emojiSize;

  @override
  Widget build(BuildContext context) {
    final colors = formatGradient(context, card.format);
    final url = card.coverUrl;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: url != null
            ? CachedNetworkImage(imageUrl: url, fit: BoxFit.cover)
            : Center(
                child: Text(card.format.emoji, style: TextStyle(fontSize: emojiSize)),
              ),
      ),
    );
  }
}

/// Card for rails (fixed width) and lists (full width, horizontal layout).
class QuizCardTile extends StatelessWidget {
  const QuizCardTile({
    required this.card,
    super.key,
    this.width,
    this.horizontal = false,
    this.onTap,
  });

  final QuizCard card;
  final double? width;
  final bool horizontal;
  final VoidCallback? onTap;

  static const double railWidth = 180;
  static const double _pad = 10;
  static const double _coverAspect = 16 / 10;

  static double _titleBox(TextScaler scaler) =>
      2 * scaler.scale(LammaType.titleMd.fontSize!) * LammaType.titleMd.height!;

  static double _line(TextScaler scaler, TextStyle style) =>
      scaler.scale(style.fontSize!) * style.height!;

  /// Height of the vertical card at [railWidth], room for a category line and a two-line title
  /// at the current text scale. The stats row sits at the bottom, so every card in a rail
  /// keeps it on one baseline.
  static double railHeight(BuildContext context, {double width = railWidth}) {
    final scaler = MediaQuery.textScalerOf(context);
    return 2 * _pad +
        2 + // border
        (width - 2 * _pad) / _coverAspect +
        8 +
        _line(scaler, LammaType.labelSm) + // category, reserved even when absent
        _titleBox(scaler) +
        4 +
        _line(scaler, LammaType.labelSm).clamp(14, double.infinity) +
        4;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final stats = Row(
      children: [
        Icon(Icons.play_circle_outline_rounded, size: 14, color: c.textMuted),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            l10n.plays(card.plays),
            style: LammaType.labelSm.copyWith(color: c.textMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 10),
        Icon(Icons.timer_outlined, size: 14, color: c.textMuted),
        const SizedBox(width: 3),
        Text('${card.minutes}′', style: LammaType.labelSm.copyWith(color: c.textMuted)),
        if (card.difficulty != null) ...[
          const Spacer(),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: c.difficulty(card.difficulty!.wire),
              shape: BoxShape.circle,
            ),
          ),
        ],
      ],
    );
    // Quiz content follows the quiz's language, not the UI's; full width so an Arabic title
    // still starts at the right in the English UI.
    final title = SizedBox(
      width: double.infinity,
      child: Text(
        card.title,
        textDirection: AppLocale.directionFor(card.lang),
        style: LammaType.titleMd.copyWith(color: c.textPrimary),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final category = card.category == null
        ? const SizedBox.shrink()
        : Text(
            card.category!.localized(arabic),
            style: LammaType.labelSm.copyWith(color: c.saffronText),
            maxLines: 1,
          );
    final tap = onTap ?? () => context.push(Routes.quiz(card.id));
    if (horizontal) {
      return GlowCard(
        onTap: tap,
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            SizedBox(width: 72, height: 72, child: QuizCover(card: card, emojiSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [category, title, const SizedBox(height: 6), stats],
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      width: width ?? railWidth,
      height: railHeight(context, width: width ?? railWidth),
      child: GlowCard(
        onTap: tap,
        padding: const EdgeInsets.all(_pad),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: _coverAspect,
              child: QuizCover(card: card),
            ),
            const SizedBox(height: 8),
            category,
            title,
            const Spacer(),
            stats,
          ],
        ),
      ),
    );
  }
}
