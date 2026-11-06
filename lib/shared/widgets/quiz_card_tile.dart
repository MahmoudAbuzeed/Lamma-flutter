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
  return switch (f) {
    QuizFormat.classic => [c.lilac, c.surfaceRaised],
    QuizFormat.multipleChoice => [c.lagoon, c.surfaceRaised],
    QuizFormat.clickable => [c.coin, c.surfaceRaised],
    QuizFormat.pictureClick => [c.coral, c.surfaceRaised],
    QuizFormat.map => [c.correct, c.surfaceRaised],
    QuizFormat.grid => [c.lilac, c.lagoon],
    QuizFormat.orderUp => [c.saffron, c.coral],
    QuizFormat.sortable => [c.lagoon, c.lilac],
    QuizFormat.slideshow => [c.coral, c.lilac],
    QuizFormat.pictureBox => [c.saffron, c.lagoon],
    QuizFormat.unknown => [c.surfaceRaised, c.surface],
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

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final stats = Row(
      children: [
        Icon(Icons.play_circle_outline_rounded, size: 14, color: c.textMuted),
        const SizedBox(width: 3),
        Text(l10n.plays(card.plays), style: LammaType.labelSm.copyWith(color: c.textMuted)),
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
    final title = Text(
      card.title,
      style: LammaType.titleMd.copyWith(color: c.textPrimary),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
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
      width: width ?? 180,
      child: GlowCard(
        onTap: tap,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: 16 / 10,
              child: QuizCover(card: card),
            ),
            const SizedBox(height: 8),
            category,
            SizedBox(height: 44, child: title),
            const SizedBox(height: 4),
            stats,
          ],
        ),
      ),
    );
  }
}
