import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../core/theme/theme.dart';
import '../../features/quiz/domain/quiz_card.dart';
import '../motion/motion.dart';
import 'quiz_card_tile.dart';
import 'section_header.dart';

/// Title + horizontal rail of quiz cards. Shows a skeleton while [cards] is
/// null and nothing when it is empty.
class SectionRail extends StatelessWidget {
  const SectionRail({
    required this.title,
    required this.cards,
    super.key,
    this.subtitle,
    this.leading,
    this.onSeeAll,
    this.onPick,
    this.cardWidth = QuizCardTile.railWidth,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<QuizCard>? cards;
  final VoidCallback? onSeeAll;

  /// What a tap on a card does; it opens the quiz's page when null.
  final ValueChanged<QuizCard>? onPick;
  final double cardWidth;

  static final _placeholder = List.generate(
    3,
    (i) => QuizCard(
      id: 'skeleton-$i',
      title: 'Skeleton title here',
      plays: 120,
      estimatedSeconds: 180,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final loading = cards == null;
    final list = loading ? _placeholder : cards!;
    if (!loading && list.isEmpty) return const SizedBox.shrink();
    return Skeletonizer(
      enabled: loading,
      effect: ShimmerEffect(baseColor: c.surface, highlightColor: c.surfaceRaised),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(
            title: title,
            subtitle: subtitle,
            leading: leading,
            onSeeAll: loading ? null : onSeeAll,
          ),
          const SizedBox(height: LammaSpace.md),
          SizedBox(
            height: QuizCardTile.railHeight(context, width: cardWidth),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
              itemBuilder: (context, i) => StaggerIn(
                index: i,
                horizontal: true,
                child: QuizCardTile(
                  card: list[i],
                  width: cardWidth,
                  onTap: onPick == null ? null : () => onPick!(list[i]),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
