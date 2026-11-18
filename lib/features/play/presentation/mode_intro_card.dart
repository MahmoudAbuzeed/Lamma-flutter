import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/mode_style.dart';
import 'countdown_big.dart';

/// "Get ready": the cover flies in from the quiz page, the mode shows its emblem and rules,
/// Nour wears the costume, and the countdown runs once the preload is done.
class ModeIntroCard extends StatelessWidget {
  const ModeIntroCard({
    required this.card,
    required this.mode,
    required this.countdown,
    super.key,
    this.rules,
    this.difficulty,
  });

  final QuizCard card;
  final Mode? mode;

  /// The rules as played (the level applied); the mode's own when null.
  final ModeRules? rules;
  final DifficultyLevel? difficulty;

  /// Null while loading; 3, 2, 1, then 0 for the go line.
  final int? countdown;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final style = mode == null ? null : modeStyleOf(context, mode!);
    final accent = style?.accent ?? c.saffron;
    final effective = rules ?? mode?.parsed;
    final tags = effective == null ? const <String>[] : ruleTagsFor(effective).take(3).toList();
    final count = countdown;
    final mood = count == null
        ? MascotMood.thinking
        : (count > 0 ? MascotMood.idle : MascotMood.celebrate);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: GlowCard(
            glow: GlowLevel.hero,
            accent: accent,
            padding: const EdgeInsets.all(LammaSpace.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Hero(
                  tag: 'cover-${card.id}',
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: QuizCover(card: card, radius: LammaRadius.lg, emojiSize: 56),
                  ),
                ),
                const SizedBox(height: LammaSpace.md),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: ShapeDecoration(
                        color: accent.withValues(alpha: 0.22),
                        shape: LammaShape.squircle(LammaRadius.md),
                      ),
                      alignment: Alignment.center,
                      child: Text(style?.emblem ?? '🎯', style: const TextStyle(fontSize: 22)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            mode?.name ?? l10n.getReady,
                            style: LammaType.titleLg.copyWith(color: c.textPrimary),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tags.isNotEmpty || difficulty != null)
                            Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              children: [
                                if (difficulty != null) DifficultyBadge(level: difficulty),
                                for (final t in tags) RuleChip(t),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LammaSpace.md),
                Mascot(size: 96, mood: mood, costume: style?.costume ?? MascotCostume.none),
                const SizedBox(height: LammaSpace.sm),
                SizedBox(
                  height: 84,
                  child: Center(
                    child: count == null
                        ? Text(
                            l10n.loading,
                            style: LammaType.titleMd.copyWith(color: c.textSecondary),
                          )
                        : CountdownBig(value: count, goLabel: l10n.go),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
