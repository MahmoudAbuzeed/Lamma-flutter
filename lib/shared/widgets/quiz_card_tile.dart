import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lamma_contracts/lamma_contracts.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../core/l10n/l10n.dart';
import '../../core/media/media_url.dart';
import '../../core/router/routes.dart';
import '../../core/theme/theme.dart';
import '../../features/monetization/presentation/premium_mark.dart';
import '../../features/quiz/domain/quiz_card.dart';
import '../../features/quiz/domain/quiz_enums.dart';
import '../../features/quiz/presentation/format_label.dart';
import '../motion/motion.dart';
import 'flip_button.dart';
import 'glass_pane.dart';
import 'glow_card.dart';
import 'lamma_button.dart';
import 'lamma_emoji.dart';
import 'quiz_style.dart';

/// The two stops of a format's pane, for surfaces that tint themselves by format.
List<Color> formatGradient(BuildContext context, QuizFormat f) {
  final pane = context.pane(formatHue(f));
  return [pane.top, pane.bottom];
}

/// Cover art: the quiz's own cover image when it has one, otherwise a glass pane in its
/// category's colour holding the category's picture. A premium pack carries its mark in
/// a corner.
class QuizCover extends StatelessWidget {
  const QuizCover({
    required this.card,
    super.key,
    this.radius = LammaRadius.md,
    this.emojiSize,
    this.lattice = true,
  });

  final QuizCard card;
  final double radius;

  /// Size of the picture; by default it scales with the cover.
  final double? emojiSize;
  final bool lattice;

  @override
  Widget build(BuildContext context) {
    final cover = _cover(context);
    if (!card.isPremium) return cover;
    return Stack(
      // The cover keeps the box it was given: a loose stack would let a picture shrink.
      fit: StackFit.passthrough,
      children: [
        cover,
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, box) {
              final side = box.biggest.shortestSide;
              return Align(
                alignment: AlignmentDirectional.bottomStart,
                child: Padding(
                  padding: EdgeInsets.all(side >= _roomyFrom ? LammaSpace.sm - 2 : 3),
                  child: PremiumMark(size: (side * 0.28).clamp(18.0, 30.0)),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cover(BuildContext context) {
    // Cards carry the cover's id; its public link never expires (`GET media/:id/cover`).
    final id = card.coverMediaId;
    final url = card.coverUrl ?? (id == null ? null : resolveMediaUrl('/api/media/$id/cover'));
    if (url != null) {
      return ClipPath(
        clipper: ShapeBorderClipper(shape: LammaShape.squircle(radius)),
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.center,
              end: Alignment.bottomCenter,
              colors: [Colors.black.withValues(alpha: 0), Colors.black.withValues(alpha: 0.28)],
            ),
          ),
          child: CachedNetworkImage(
            imageUrl: url,
            // Signed URLs change on every response; the media id does not.
            cacheKey: card.coverMediaId == null ? null : 'cover:${card.coverMediaId}',
            fit: BoxFit.cover,
            errorWidget: (_, _, _) => _pane(),
          ),
        ),
      );
    }
    return _pane();
  }

  /// Covers of one category share its picture, so each quiz gets one of three compositions
  /// (and the format in a corner) to keep a rail from looking stamped. Thumbnails are too
  /// small for either and stay centred.
  Widget _pane() => LayoutBuilder(
    builder: (context, box) {
      final side = box.biggest.shortestSide;
      final roomy = side >= _roomyFrom;
      // Where the picture's centre sits (as an alignment), its size against the cover's
      // short side, and its tilt.
      final (at, scale, tilt) = switch (roomy ? card.coverVariant : 0) {
        1 => (const AlignmentDirectional(0.52, 0.42), 0.95, -0.14),
        2 => (const AlignmentDirectional(-0.42, 0.38), 0.78, 0.12),
        _ => (AlignmentDirectional.center, 0.62, 0.0),
      };
      final size = emojiSize ?? (side * scale).clamp(24.0, 128.0);
      final badge = (side * 0.26).clamp(20.0, 30.0);
      final shift = at.resolve(Directionality.of(context));
      return Skeleton.leaf(
        child: GlassPane(
          hue: card.hue,
          radius: radius,
          padding: EdgeInsets.zero,
          lattice: lattice,
          shadow: false,
          glowAt: at,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(
                child: Transform.translate(
                  offset: Offset(shift.x * box.biggest.width / 2, shift.y * box.biggest.height / 2),
                  child: Transform.rotate(
                    angle: tilt,
                    child: LammaEmoji(card.art, size: size),
                  ),
                ),
              ),
              if (roomy && card.showsFormatBadge)
                PositionedDirectional(
                  start: LammaSpace.sm - 2,
                  top: LammaSpace.sm - 2,
                  child: Container(
                    width: badge,
                    height: badge,
                    alignment: Alignment.center,
                    decoration: ShapeDecoration(
                      color: context.pane(card.hue).onFaint,
                      shape: const CircleBorder(),
                    ),
                    child: LammaEmoji(card.format.emoji, size: badge * 0.62),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  static const double _roomyFrom = 88;
}

/// Card for rails (fixed width) and lists (full width, horizontal layout). Rail cards turn
/// over from a corner button to show the description and a quick Play; the card itself
/// still opens the quiz.
class QuizCardTile extends StatefulWidget {
  const QuizCardTile({
    required this.card,
    super.key,
    this.width,
    this.horizontal = false,
    this.onTap,
    this.flippable = true,
    this.byline = false,
  });

  final QuizCard card;
  final double? width;
  final bool horizontal;
  final VoidCallback? onTap;

  /// A player's pack: who made it in place of the category, and how many
  /// questions in place of the minutes.
  final bool byline;

  /// Rail cards only; the horizontal list row never turns.
  final bool flippable;

  static const double railWidth = 184;
  static const double _pad = 8;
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
  State<QuizCardTile> createState() => _QuizCardTileState();
}

class _QuizCardTileState extends State<QuizCardTile> {
  bool _flipped = false;

  QuizCard get card => widget.card;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final muted = LammaType.labelSm.copyWith(color: c.textMuted);
    final difficulty = card.difficulty;
    Widget stat(IconData icon, String text, {String? semantics, Color? color}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: LammaIconSize.xs, color: color ?? c.textMuted),
        const SizedBox(width: 3),
        Flexible(
          child: Text(
            text,
            style: color == null ? muted : muted.copyWith(color: color),
            semanticsLabel: semantics,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    final played = stat(LammaIcons.playCircle, card.playedLabel(l10n), color: c.textSecondary);
    final length = widget.byline
        ? Text(
            card.questionsLabel(l10n),
            style: muted,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          )
        : stat(
            LammaIcons.timer,
            l10n.minutesShort(card.minutes),
            semantics: l10n.minutesLong(card.minutes),
          );
    final level = difficulty == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The colour alone said nothing; amber as small text would not be readable.
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: c.difficulty(difficulty.wire),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  difficulty.label(l10n),
                  style: muted,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          );
    // The title keeps its own language's direction, so its words and punctuation read
    // right, but lines up with the card's other lines: a title on the far side of a card
    // whose label and stats sit on this side looked misplaced.
    final title = SizedBox(
      width: double.infinity,
      child: EmojiText(
        card.title,
        textDirection: AppLocale.directionFor(card.lang),
        textAlign: Directionality.of(context) == TextDirection.rtl
            ? TextAlign.right
            : TextAlign.left,
        style: LammaType.titleMd.copyWith(color: c.textPrimary),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
    final author = card.author;
    final maker = author == null
        ? null
        : (author.name.trim().isNotEmpty ? author.name : author.username);
    // The catalogue has the same quiz in Egyptian and in Standard Arabic; a search
    // list shows both, and the dialect is what tells them apart.
    final dialect = switch (card.lang) {
      'ar-EG' => l10n.dialectEgyptian,
      'ar' => l10n.dialectStandard,
      _ => null,
    };
    final categoryText = widget.byline && maker != null && maker.isNotEmpty
        ? l10n.byAuthor(maker)
        : card.category?.localized(arabic) ?? card.format.label(l10n);
    final category = Text(
      widget.horizontal && !widget.byline && dialect != null
          ? '$categoryText · $dialect'
          : categoryText,
      style: LammaType.labelSm.copyWith(color: c.saffronText),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final tap = widget.onTap ?? () => context.push(Routes.quiz(card.id));
    final edge = card.isPremium ? BorderSide(color: c.coin, width: 1.5) : null;
    if (widget.horizontal) {
      return GlowCard(
        onTap: tap,
        borderSide: edge,
        padding: const EdgeInsets.all(QuizCardTile._pad),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: QuizCover(
                card: card,
                radius: LammaRadius.inner(LammaRadius.lg, QuizCardTile._pad),
                lattice: false,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  category,
                  title,
                  const SizedBox(height: 6),
                  Wrap(spacing: 10, runSpacing: 2, children: [played, length, ?level]),
                ],
              ),
            ),
          ],
        ),
      );
    }
    final width = widget.width ?? QuizCardTile.railWidth;
    final front = GlowCard(
      onTap: tap,
      borderSide: edge,
      padding: const EdgeInsets.all(QuizCardTile._pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              AspectRatio(
                aspectRatio: QuizCardTile._coverAspect,
                child: QuizCover(
                  card: card,
                  radius: LammaRadius.inner(LammaRadius.lg, QuizCardTile._pad),
                ),
              ),
              // Clear of the premium mark in the opposite corner.
              PositionedDirectional(
                start: 44,
                end: 6,
                bottom: 6,
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: _PlayedPill(card.playedLabel(l10n), played: card.plays > 0),
                ),
              ),
              if (widget.flippable)
                PositionedDirectional(
                  top: 2,
                  end: 2,
                  child: FlipButton(
                    tooltip: l10n.flipForDetails,
                    icon: LammaIcons.info,
                    onGlass: true,
                    onTap: () => setState(() => _flipped = true),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          category,
          title,
          const Spacer(),
          Row(
            children: [
              Flexible(child: length),
              if (level != null) ...[const SizedBox(width: LammaSpace.sm), Flexible(child: level)],
            ],
          ),
        ],
      ),
    );
    final box = SizedBox(
      width: width,
      height: QuizCardTile.railHeight(context, width: width),
      child: widget.flippable
          ? FlipCard(
              flipped: _flipped,
              front: front,
              back: _Back(
                card: card,
                arabic: arabic,
                stats: played,
                onFlipBack: () => setState(() => _flipped = false),
              ),
            )
          : front,
    );
    return box;
  }
}

/// How often a pack was played, on its cover: dark glass, readable over any picture.
class _PlayedPill extends StatelessWidget {
  const _PlayedPill(this.label, {required this.played});

  final String label;
  final bool played;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 3),
    decoration: ShapeDecoration(color: Colors.black.withValues(alpha: 0.6), shape: LammaShape.chip),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (played) ...[
          const Icon(LammaIcons.playCircle, size: LammaIconSize.xs, color: LammaPanes.cream),
          const SizedBox(width: 3),
        ],
        Flexible(
          child: Text(
            label,
            style: LammaType.labelSm.copyWith(color: LammaPanes.cream),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
}

/// Description, stats and a quick Play that lands on the quiz with its default mode picked.
class _Back extends StatelessWidget {
  const _Back({
    required this.card,
    required this.arabic,
    required this.stats,
    required this.onFlipBack,
  });

  final QuizCard card;
  final bool arabic;
  final Widget stats;
  final VoidCallback onFlipBack;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final description = card.description;
    final avg = card.avgScorePct;
    return GlowCard(
      padding: const EdgeInsets.all(QuizCardTile._pad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  card.category?.localized(arabic) ?? card.format.label(l10n),
                  style: LammaType.labelSm.copyWith(color: c.saffronText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              FlipButton(tooltip: l10n.flipBack, onTap: onFlipBack),
            ],
          ),
          SizedBox(
            width: double.infinity,
            child: EmojiText(
              card.title,
              textDirection: AppLocale.directionFor(card.lang),
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: ClipRect(
              child: SizedBox(
                width: double.infinity,
                child: Text(
                  description == null || description.isEmpty ? l10n.noDescription : description,
                  textDirection: AppLocale.directionFor(card.lang),
                  style: LammaType.bodySm.copyWith(color: c.textSecondary),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          if (avg != null)
            Text(
              l10n.avgScorePct(avg.round()),
              style: LammaType.labelSm.copyWith(color: c.textMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            )
          else
            stats,
          const SizedBox(height: 6),
          LammaButton(
            label: l10n.playCta,
            icon: const Icon(LammaIcons.play),
            size: LammaButtonSize.md,
            onPressed: () => context.push(Routes.quiz(card.id, modeId: card.defaultModeId)),
          ),
        ],
      ),
    );
  }
}
