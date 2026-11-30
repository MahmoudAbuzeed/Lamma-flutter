import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import 'lamma_emoji.dart';

extension PlayDifficultyLabel on PlayDifficulty {
  String get emoji => switch (this) {
    PlayDifficulty.easy => '🙂',
    PlayDifficulty.medium => '😎',
    PlayDifficulty.hard => '🐈',
    PlayDifficulty.random => '🎲',
  };

  String label(L10n l10n) => switch (this) {
    PlayDifficulty.easy => l10n.difficultyEasy,
    PlayDifficulty.medium => l10n.difficultyMedium,
    PlayDifficulty.hard => l10n.difficultyHard,
    PlayDifficulty.random => l10n.difficultyRandom,
  };
}

extension DifficultyLevelLabel on DifficultyLevel {
  PlayDifficulty get choice => PlayDifficulty.values[index];

  String get emoji => choice.emoji;

  String label(L10n l10n) => choice.label(l10n);
}

/// Easy / medium / hard / random, as one segmented row tinted with the level's colour.
class DifficultyPicker extends StatelessWidget {
  const DifficultyPicker({
    required this.value,
    required this.onChanged,
    super.key,
    this.enabled = true,
    this.compact = false,
    this.showHeader = true,
  });

  final PlayDifficulty value;
  final ValueChanged<PlayDifficulty> onChanged;
  final bool enabled;

  /// Emoji only, for narrow rows.
  final bool compact;
  final bool showHeader;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final color = c.difficulty(value.level?.wire);
    final large = MediaQuery.textScalerOf(context).scale(10) > 12;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showHeader) ...[
          Text(l10n.difficultyLevel, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
          const SizedBox(height: 6),
        ],
        SegmentedButton<PlayDifficulty>(
          segments: [
            for (final d in PlayDifficulty.values)
              ButtonSegment(
                value: d,
                tooltip: compact ? d.label(l10n) : null,
                label: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // At large text sizes the word needs the emoji's room to stay whole.
                    if (compact || !large) LammaEmoji(d.emoji, size: LammaIconSize.md),
                    if (!compact) ...[
                      if (!large) const SizedBox(width: LammaSpace.xs),
                      Flexible(
                        child: Text(d.label(l10n), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ],
                  ],
                ),
              ),
          ],
          selected: {value},
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          style: SegmentedButton.styleFrom(
            selectedBackgroundColor: color.withValues(alpha: color.a * 0.22),
            selectedForegroundColor: color,
            textStyle: LammaType.labelMd,
          ),
          onSelectionChanged: enabled ? (s) => onChanged(s.first) : null,
        ),
        if (value == PlayDifficulty.random && !compact) ...[
          const SizedBox(height: 4),
          Text(l10n.difficultyRandomHint, style: LammaType.labelMd.copyWith(color: c.textMuted)),
        ],
      ],
    );
  }
}

/// A small chip naming a level (or the random die while none is drawn yet).
class DifficultyBadge extends StatelessWidget {
  const DifficultyBadge({super.key, this.level, this.choice});

  final DifficultyLevel? level;

  /// Shown when no level is resolved yet (a lobby set to random).
  final PlayDifficulty? choice;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final d = level?.choice ?? choice ?? PlayDifficulty.medium;
    final color = c.difficulty(d.level?.wire);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: color.a * 0.18),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: color.a * 0.6)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LammaEmoji(d.emoji, size: LammaIconSize.sm),
          const SizedBox(width: LammaSpace.xs),
          Text(d.label(l10n), style: LammaType.labelMd.copyWith(color: c.textPrimary), maxLines: 1),
        ],
      ),
    );
  }
}
