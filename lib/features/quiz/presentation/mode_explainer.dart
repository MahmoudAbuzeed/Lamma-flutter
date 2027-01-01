import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/mode.dart';
import 'mode_style.dart';

/// A way to play in plain words: what it is, the time for a question, how it is won or lost.
typedef ModeWords = ({String what, String time, List<String> ends});

/// The words for [mode] under [rules] (its own rules, or those of a level). [live] is a game in
/// a room, where a clock for the whole quiz is shared out between its questions.
ModeWords modeWordsOf(L10n l10n, Mode mode, ModeRules rules, {bool live = false}) {
  final own = mode.description;
  final what = switch (mode.slug) {
    'classic' => l10n.modeWhatClassic,
    'sudden-death' => l10n.modeWhatSuddenDeath,
    'speed-run' => l10n.modeWhatSpeedRun,
    'wager-party' => l10n.modeWhatWagerParty,
    'buzzer' => l10n.modeWhatBuzzer,
    'trivia-bingo' => l10n.modeWhatTriviaBingo,
    'party' => l10n.modeWhatParty,
    'teams' => l10n.modeWhatTeams,
    'where-is-it' => l10n.gameWhereIsItLine,
    'hidden-picture' => l10n.gameHiddenPictureLine,
    _ => own != null && own.isNotEmpty ? own : l10n.modeWhatClassic,
  };
  final time = mode.isParty
      ? l10n.modeTimeHost
      : switch (rules.timer.kind) {
          TimerKind.perItem => l10n.modeTimeQuestion(rules.timer.seconds),
          TimerKind.quiz => live ? l10n.modeTimeShared : l10n.modeTimeQuiz,
          TimerKind.none => l10n.modeTimeNone,
        };
  final out = rules.suddenDeath || rules.minefield.enabled;
  final ends = mode.isParty
      ? [l10n.modeEndParty]
      : mode.isTeams
      ? [l10n.modeEndTeams]
      : [
          if (rules.bingo.enabled) l10n.modeEndBingo,
          if (rules.wager.enabled) l10n.modeEndWager else l10n.modeEndScore,
          if (rules.suddenDeath)
            l10n.modeEndSuddenDeath
          else if (rules.minefield.enabled)
            l10n.modeEndLives(rules.minefield.lives),
          if (rules.buzzer.enabled && rules.buzzer.lockoutAfterWrong) l10n.modeEndBuzzer,
          if (!rules.wager.enabled && !out)
            if (rules.scoring.wrongPenalty < 0)
              l10n.modeEndPenalty
            else if (!rules.buzzer.enabled)
              l10n.modeEndNoPenalty,
        ];
  return (what: what, time: time, ends: ends);
}

/// Under the modes: how the picked one is played.
class ModeExplainer extends StatelessWidget {
  const ModeExplainer({
    required this.mode,
    super.key,
    this.rules,
    this.live = false,
    this.onPlay,
    this.playing = false,
  });

  final Mode mode;

  /// The rules as they will be played (a level applied); the mode's own when null.
  final ModeRules? rules;
  final bool live;

  /// Shows a Play button, where the page has none of its own.
  final VoidCallback? onPlay;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = modeStyleOf(context, mode);
    final words = modeWordsOf(context.l10n, mode, rules ?? mode.parsed, live: live);
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: LammaSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(icon, size: LammaIconSize.sm, color: c.saffronText),
          ),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Text(text, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
          ),
        ],
      ),
    );
    final card = GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      accent: style.accent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              LammaEmoji(style.emblem, size: LammaIconSize.lg),
              const SizedBox(width: LammaSpace.sm),
              Expanded(
                child: Text(
                  mode.name,
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(words.what, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
          line(LammaIcons.timer, words.time),
          for (final end in words.ends) line(LammaIcons.trophy, end),
          if (onPlay != null) ...[
            const SizedBox(height: LammaSpace.md),
            LammaButton(label: context.l10n.playCta, loading: playing, onPressed: onPlay),
          ],
        ],
      ),
    );
    // With no motion the size just changes: an AnimatedSize of no duration breaks its own layout.
    if (!context.motion.decor) return card;
    return AnimatedSize(duration: Motion.fast, alignment: Alignment.topCenter, child: card);
  }
}
