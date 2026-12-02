import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/quiz_card_tile.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../play/domain/play_models.dart';
import '../../../quiz/presentation/format_label.dart';

/// "Continue": the quizzes played most recently, each with how the last go went and a way
/// straight back in.
class ResumeRail extends StatelessWidget {
  const ResumeRail({required this.title, required this.plays, super.key, this.onSeeAll});

  final String title;

  /// Newest first, one per quiz, each with its quiz attached.
  final List<PlayHistoryEntry> plays;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (plays.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: title, onSeeAll: onSeeAll),
        const SizedBox(height: LammaSpace.md),
        SizedBox(
          height: ResumeCard.height(context),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            itemCount: plays.length,
            separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
            itemBuilder: (context, i) => ResumeCard(play: plays[i]),
          ),
        ),
      ],
    );
  }
}

class ResumeCard extends StatelessWidget {
  const ResumeCard({required this.play, super.key});

  final PlayHistoryEntry play;

  static const double width = 272;
  static const double _pad = 8;
  static const double _cover = 68;

  /// Tall enough for the cover or, at large text sizes, for two title lines and the result.
  static double height(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    double line(TextStyle s) => scaler.scale(s.fontSize!) * s.height!;
    final text = 2 * line(LammaType.titleMd) + 2 + line(LammaType.labelMd);
    // A title in the other script falls back to a font with taller lines than the style's.
    return 2 * _pad + 2 + (text > _cover ? text : _cover) + 4;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final quiz = play.quiz!;
    void open() => context.push(Routes.quiz(quiz.id));
    return SizedBox(
      width: width,
      child: GlowCard(
        onTap: open,
        padding: const EdgeInsets.all(_pad),
        child: Row(
          children: [
            SizedBox.square(
              dimension: _cover,
              child: QuizCover(
                card: quiz,
                radius: LammaRadius.inner(LammaRadius.lg, _pad),
                lattice: false,
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: SizedBox(
                      width: double.infinity,
                      child: Text(
                        quiz.title,
                        textDirection: AppLocale.directionFor(quiz.lang),
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    play.total > 0
                        ? l10n.lastResult(play.correct, play.total)
                        : quiz.questionsLabel(l10n),
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            DecoratedBox(
              decoration: ShapeDecoration(color: c.saffron, shape: const CircleBorder()),
              child: Padding(
                padding: const EdgeInsets.all(LammaSpace.sm + 2),
                child: Icon(LammaIcons.play, size: LammaIconSize.sm, color: c.onSaffron),
              ),
            ),
            const SizedBox(width: LammaSpace.xs),
          ],
        ),
      ),
    );
  }
}
