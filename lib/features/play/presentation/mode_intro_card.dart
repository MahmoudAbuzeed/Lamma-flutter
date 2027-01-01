import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/quiz_card_tile.dart';
import '../../../shared/widgets/quiz_style.dart';
import '../../../shared/widgets/widgets.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../quiz/domain/mode.dart';
import '../../quiz/domain/quiz_card.dart';
import '../../quiz/presentation/format_label.dart';
import '../../quiz/presentation/mode_style.dart';
import 'countdown_big.dart';

/// "Get ready": a pane in the quiz's colour. The cover flies in from the quiz page, the mode
/// shows its emblem and rules, Nour waits, and the countdown runs once the preload is done.
class ModeIntroCard extends StatelessWidget {
  const ModeIntroCard({
    required this.card,
    required this.mode,
    required this.countdown,
    super.key,
    this.rules,
    this.difficulty,
    this.clockSeconds,
  });

  final QuizCard card;
  final Mode? mode;

  /// The rules as played (the level applied); the mode's own when null.
  final ModeRules? rules;
  final DifficultyLevel? difficulty;

  /// The clock as it will run (the quiz's own limit, the level applied); the
  /// rules' timer when null.
  final int? clockSeconds;

  /// Null while loading; 3, 2, 1, then 0 for the go line.
  final int? countdown;

  static const double _pad = LammaSpace.lg + LammaSpace.xs;
  static const double _cover = 56;
  static const double _emblem = 64;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    final pane = context.pane(card.hue);
    final style = mode == null ? null : modeStyleOf(context, mode!);
    final effective = rules ?? mode?.parsed;
    final tags = effective == null
        ? const <String>[]
        : [
            // The first tag is always the timer; it reads as the clock will run.
            _timerTag(l10n, effective.timer.kind, clockSeconds ?? effective.timer.seconds),
            if (GameKey.of(mode?.slug) == null) ...ruleTagsFor(effective).skip(1).take(2),
          ];
    // A game is its pack and its mode in one, at a level of its own: one name, no rules in
    // pictures (its page has just said how it is played).
    final game = GameKey.of(mode?.slug);
    final level = game == null ? difficulty : null;
    final count = countdown;
    final mood = count == null
        ? MascotMood.thinking
        : (count > 0 ? MascotMood.idle : MascotMood.celebrate);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: GlassPane(
            hue: card.hue,
            hero: true,
            radius: LammaRadius.xl,
            padding: const EdgeInsets.all(_pad),
            // Behind the emblem.
            glowAt: const AlignmentDirectional(0.7, -0.28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (game == null) ...[
                  Row(
                    children: [
                      Hero(
                        tag: 'cover-${card.id}',
                        child: SizedBox.square(
                          dimension: _cover,
                          child: QuizCover(
                            card: card,
                            radius: LammaRadius.inner(LammaRadius.xl, _pad),
                            lattice: false,
                          ),
                        ),
                      ),
                      const SizedBox(width: LammaSpace.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              card.category?.localized(arabic) ?? card.format.label(l10n),
                              style: LammaType.labelMd.copyWith(color: pane.onMuted),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            SizedBox(
                              width: double.infinity,
                              child: Text(
                                card.title,
                                textDirection: AppLocale.directionFor(card.lang),
                                style: LammaType.titleMd.copyWith(color: pane.on),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.lg),
                  Divider(height: 1, thickness: 1, color: pane.onFaint),
                  const SizedBox(height: LammaSpace.lg),
                ],
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            game?.title(l10n) ?? mode?.name ?? l10n.getReady,
                            style: LammaType.displaySm.copyWith(color: pane.on),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (tags.isNotEmpty || level != null) ...[
                            const SizedBox(height: LammaSpace.sm),
                            Wrap(
                              spacing: LammaSpace.xs,
                              runSpacing: LammaSpace.xs,
                              children: [
                                if (level != null)
                                  _PaneChip(
                                    pane: pane,
                                    picture: LevelMark(
                                      level.choice,
                                      color: pane.on,
                                      size: LammaIconSize.xs,
                                    ),
                                    label: level.label(l10n),
                                  ),
                                for (final t in tags) RuleChip(t, pane: pane),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: LammaSpace.md),
                    LammaEmoji(style?.emblem ?? '🎯', size: _emblem),
                  ],
                ),
                const SizedBox(height: LammaSpace.md),
                Mascot(size: 96, mood: mood),
                const SizedBox(height: LammaSpace.sm),
                SizedBox(
                  height: 84,
                  child: Center(
                    child: count == null
                        ? Text(l10n.loading, style: LammaType.titleMd.copyWith(color: pane.onMuted))
                        : CountdownBig(
                            value: count,
                            goLabel: l10n.go,
                            color: pane.on,
                            accent: pane.on,
                          ),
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

String _timerTag(L10n l10n, TimerKind kind, int seconds) {
  final length = seconds >= 60 && seconds % 60 == 0
      ? l10n.minutesLong(seconds ~/ 60)
      : l10n.secondsShort(seconds);
  return switch (kind) {
    TimerKind.quiz => '⏱️ $length',
    TimerKind.perItem => '⏱️ $length/❓',
    TimerKind.none => '⏱️ ∞',
  };
}

/// The level as a frosted capsule, sized to sit in a row of [RuleChip]s.
class _PaneChip extends StatelessWidget {
  const _PaneChip({required this.pane, required this.picture, required this.label});

  final PanePalette pane;
  final Widget picture;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(6, 2, LammaSpace.sm, 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            picture,
            const SizedBox(width: LammaSpace.xs),
            Text(label, style: LammaType.labelSm.copyWith(color: pane.on), maxLines: 1),
          ],
        ),
      ),
    );
  }
}
