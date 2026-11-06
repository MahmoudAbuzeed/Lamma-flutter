import 'package:flutter/material.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../core/theme/theme.dart';
import '../../features/quiz/domain/quiz_card.dart';
import '../motion/motion.dart';
import 'quiz_card_tile.dart';

/// Title + horizontal rail of quiz cards. Shows a skeleton while [cards] is
/// null and nothing when it is empty.
class SectionRail extends StatelessWidget {
  const SectionRail({
    required this.title,
    required this.cards,
    super.key,
    this.onSeeAll,
    this.emoji,
  });

  final String title;
  final List<QuizCard>? cards;
  final VoidCallback? onSeeAll;
  final String? emoji;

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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: Row(
              children: [
                if (emoji != null) ...[
                  Text(emoji!, style: const TextStyle(fontSize: 20)),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Text(title, style: LammaType.displaySm.copyWith(color: c.textPrimary)),
                ),
                if (onSeeAll != null)
                  IconButton(
                    onPressed: onSeeAll,
                    icon: Icon(Icons.arrow_forward_rounded, color: c.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 232,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (context, i) => StaggerIn(
                index: i,
                horizontal: true,
                child: QuizCardTile(card: list[i]),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
