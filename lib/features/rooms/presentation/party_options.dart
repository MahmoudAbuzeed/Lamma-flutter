import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart' show AnswerWay;

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/mode.dart';
import '../domain/room_models.dart';

/// One choice out of a few, side by side on a track. A value in [disabled]
/// is shown and cannot be chosen.
class PartySegments<T> extends StatelessWidget {
  const PartySegments({
    required this.values,
    required this.selected,
    required this.label,
    required this.onChanged,
    super.key,
    this.disabled = const {},
  });

  final List<T> values;
  final T selected;
  final String Function(T value) label;
  final ValueChanged<T> onChanged;
  final Set<T> disabled;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.all(LammaSpace.xs),
      decoration: ShapeDecoration(color: c.surfaceRaised, shape: const StadiumBorder()),
      child: Row(
        children: [
          for (final v in values)
            Expanded(
              child: _Segment(
                label: label(v),
                selected: v == selected,
                onTap: disabled.contains(v) ? null : () => onChanged(v),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ink = selected ? c.onSaffron : (onTap == null ? c.textMuted : c.textPrimary);
    return Semantics(
      selected: selected,
      child: Squishy(
        enabled: onTap != null && !selected,
        onTap: selected ? null : onTap,
        semanticLabel: label,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
          decoration: ShapeDecoration(
            color: selected ? c.saffron : Colors.transparent,
            shape: const StadiumBorder(),
          ),
          child: Text(
            label,
            style: LammaType.labelLg.copyWith(color: ink),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// A caption over one of the host's choices.
class PartyOption extends StatelessWidget {
  const PartyOption({required this.title, required this.child, super.key, this.note});

  final String title;
  final Widget child;

  /// A line under the choice (why some values are greyed out).
  final String? note;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
        const SizedBox(height: LammaSpace.sm),
        child,
        if (note != null) ...[
          const SizedBox(height: LammaSpace.xs),
          Text(note!, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
        ],
      ],
    );
  }
}

/// Questions per game: the usual counts that fit the quiz, or all of it
/// (null). A count the quiz cannot fill is greyed out.
class ItemCountOption extends StatelessWidget {
  const ItemCountOption({
    required this.quizItems,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  /// How many questions the quiz has; 0 while it is unknown.
  final int quizItems;
  final int? selected;
  final ValueChanged<int?> onChanged;

  /// The count a new party starts with: ten, or the whole quiz when it is shorter.
  static int? initial(int quizItems) => quizItems >= 10 ? 10 : null;

  /// [chosen] as the server will play it for a quiz of [quizItems] questions.
  static int? within(int? chosen, int quizItems) =>
      chosen == null || (quizItems > 0 && chosen >= quizItems) ? null : chosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tooMany = {
      for (final n in partyItemCounts)
        if (quizItems > 0 && n > quizItems) n,
    };
    return PartyOption(
      title: l10n.questionsPerGame,
      note: tooMany.isEmpty ? null : l10n.quizHasOnly(quizItems),
      child: PartySegments<int?>(
        values: const [...partyItemCounts, null],
        selected: within(selected, quizItems),
        disabled: tooMany,
        label: (n) => n == null ? l10n.allQuestions : '$n',
        onChanged: onChanged,
      ),
    );
  }
}

/// Seconds per question.
class ItemSecondsOption extends StatelessWidget {
  const ItemSecondsOption({required this.selected, required this.onChanged, super.key});

  static const int initial = 30;

  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PartyOption(
      title: l10n.questionTimer,
      child: PartySegments<int>(
        values: partyItemSeconds,
        selected: partyItemSeconds.contains(selected) ? selected : initial,
        label: l10n.secondsShort,
        onChanged: onChanged,
      ),
    );
  }
}

/// Choices or typing, for every question of the game.
class AnswerWaySegments extends StatelessWidget {
  const AnswerWaySegments({required this.selected, required this.onChanged, super.key});

  final AnswerWay selected;
  final ValueChanged<AnswerWay> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PartySegments<AnswerWay>(
      values: AnswerWay.values,
      selected: selected,
      label: (w) => switch (w) {
        AnswerWay.choices => l10n.answerWayChoices,
        AnswerWay.typing => l10n.answerWayTyping,
      },
      onChanged: onChanged,
    );
  }
}

/// How everyone in the room answers, which the host picks before the game.
class AnswerWayOption extends StatelessWidget {
  const AnswerWayOption({required this.selected, required this.onChanged, super.key});

  final AnswerWay selected;
  final ValueChanged<AnswerWay> onChanged;

  @override
  Widget build(BuildContext context) => PartyOption(
    title: context.l10n.answerWayTitle,
    note: context.l10n.answerWayNote,
    child: AnswerWaySegments(selected: selected, onChanged: onChanged),
  );
}

/// What the host chose, as everyone in the lobby reads it: the mode, how many questions, how
/// long each one runs or the level, and that the answers are typed when they are.
class GameSummary extends StatelessWidget {
  const GameSummary({required this.settings, required this.quizItems, super.key, this.mode});

  final RoomSettings settings;
  final int quizItems;

  /// Null while it is being read.
  final Mode? mode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final count = ItemCountOption.within(settings.nextItemCount, quizItems) ?? quizItems;
    final mode = this.mode;
    final bingo = mode?.parsed.bingo.enabled ?? false;
    final seconds = mode == null || mode.timesQuestions ? settings.nextItemSeconds : null;
    return Wrap(
      spacing: LammaSpace.sm,
      runSpacing: LammaSpace.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (mode != null) GameChip(emoji: mode.emoji, label: mode.name),
        if (count > 0 && !bingo) GameChip(icon: LammaIcons.listChecks, label: l10n.items(count)),
        if (seconds != null) GameChip(icon: LammaIcons.timer, label: l10n.secondsShort(seconds)),
        // A party's timer is the host's own number; other modes play at a level.
        if (mode != null && !mode.isParty) DifficultyBadge(choice: settings.difficulty),
        if (settings.answerWay == AnswerWay.typing && !bingo)
          GameChip(icon: LammaIcons.keyboard, label: l10n.answerWayTyped),
      ],
    );
  }
}

/// One of the host's choices as a chip.
class GameChip extends StatelessWidget {
  const GameChip({required this.label, super.key, this.icon, this.emoji});

  final IconData? icon;
  final String? emoji;
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.xs + 2),
      decoration: ShapeDecoration(color: c.surfaceRaised, shape: const StadiumBorder()),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (emoji != null)
            LammaEmoji(emoji!, size: LammaIconSize.sm)
          else if (icon != null)
            Icon(icon, size: LammaIconSize.sm, color: c.textSecondary),
          const SizedBox(width: LammaSpace.xs),
          Flexible(
            child: Text(
              label,
              style: LammaType.labelLg.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
