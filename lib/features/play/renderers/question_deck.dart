import 'package:flutter/material.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../inputs/discrete_inputs.dart';

/// One question as a card: the quiz's emblem, the question's number and level, the prompt,
/// and under it what belongs on the card (the typed answer, the hint).
class QuestionCard extends StatelessWidget {
  const QuestionCard({
    required this.number,
    required this.total,
    required this.prompt,
    required this.state,
    super.key,
    this.icon,
    this.hue,
    this.difficulty,
    this.footer,
  });

  final int number;
  final int total;
  final Widget prompt;
  final PickState state;

  /// The quiz's icon and colour (`QuizCard.icon`, `QuizCard.hue`).
  final PackIcon? icon;
  final PaneHue? hue;
  final Difficulty? difficulty;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final edge = switch (state) {
      PickState.correct => c.correct,
      PickState.wrong => c.wrong,
      _ => null,
    };
    final level = difficulty;
    final card = GlowCard(
      radius: LammaRadius.xl,
      padding: const EdgeInsets.fromLTRB(
        LammaSpace.lg,
        LammaSpace.md,
        LammaSpace.lg,
        LammaSpace.xl,
      ),
      borderSide: edge == null ? null : BorderSide(color: edge, width: 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              QuestionEmblem(icon: icon, hue: hue, state: state),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Text(
                  context.l10n.questionOf(number, total),
                  style: LammaType.statSm.copyWith(color: c.textSecondary),
                ),
              ),
              if (level != null) LevelChip(level),
            ],
          ),
          const SizedBox(height: LammaSpace.xl),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Center(child: prompt),
          ),
          if (footer != null) ...[const SizedBox(height: LammaSpace.xl), footer!],
        ],
      ),
    );
    return _Pop(on: state == PickState.correct, child: card);
  }
}

/// Gives its child a short pop each time [on] turns true: a right answer, just before the
/// card leaves. Always in the tree, so the card under it keeps its state.
class _Pop extends StatefulWidget {
  const _Pop({required this.on, required this.child});

  final bool on;
  final Widget child;

  @override
  State<_Pop> createState() => _PopState();
}

class _PopState extends State<_Pop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.bouncy);
  late final Animation<double> _scale = TweenSequence([
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 1.035).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.035, end: 1.0).chain(CurveTween(curve: Motion.back)),
      weight: 65,
    ),
  ]).animate(_c);

  @override
  void didUpdateWidget(_Pop old) {
    super.didUpdateWidget(old);
    if (widget.on && !old.on && context.motion.decor) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ScaleTransition(
    scale: _scale,
    child: RepaintBoundary(child: widget.child),
  );
}

/// The card's badge: the quiz's picture on its category colour, turning into a ✓ or ✗ once
/// the question is answered.
class QuestionEmblem extends StatelessWidget {
  const QuestionEmblem({required this.state, super.key, this.icon, this.hue});

  final PickState state;
  final PackIcon? icon;
  final PaneHue? hue;

  static const double size = 44;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(hue ?? PaneHue.teal);
    final radius = BorderRadius.circular(LammaRadius.sm + context.feel.radiusBoost);
    final Widget face = switch (state) {
      PickState.correct || PickState.wrong => DecoratedBox(
        key: ValueKey(state),
        decoration: BoxDecoration(
          color: state == PickState.correct ? c.correct : c.wrong,
          borderRadius: radius,
        ),
        child: Center(
          child: Icon(
            state == PickState.correct ? LammaIcons.check : LammaIcons.close,
            color: state == PickState.correct ? c.onCorrect : c.onWrong,
            size: 24,
          ),
        ),
      ),
      _ => DecoratedBox(
        key: const ValueKey('art'),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [pane.top, pane.bottom],
          ),
          borderRadius: radius,
        ),
        // Still: nothing decorative moves on the play screen.
        child: Center(
          child: icon == null
              ? const LammaEmoji('❓', size: 26)
              : PackIconView(icon!, color: pane.on, size: 30, play: PackIconPlay.never),
        ),
      ),
    };
    return SizedBox.square(
      dimension: size,
      child: AnimatedSwitcher(
        duration: context.motion.structure ? Motion.bouncy : Duration.zero,
        switchInCurve: Motion.overshoot,
        transitionBuilder: (child, anim) => ScaleTransition(
          scale: Tween<double>(begin: 0.6, end: 1).animate(anim),
          child: FadeTransition(opacity: anim, child: child),
        ),
        child: face,
      ),
    );
  }
}

/// A question's level as a small chip: its picture and its name in the level's colour.
class LevelChip extends StatelessWidget {
  const LevelChip(this.level, {super.key});

  final Difficulty level;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final color = c.difficulty(level.wire);
    final label = switch (level) {
      Difficulty.easy => l10n.difficultyEasy,
      Difficulty.medium => l10n.difficultyMedium,
      Difficulty.hard => l10n.difficultyHard,
      Difficulty.expert => l10n.difficultyExpert,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: color.withValues(alpha: color.a * 0.16),
        shape: StadiumBorder(
          side: BorderSide(color: color.withValues(alpha: color.a * 0.5)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          LevelMark(level.mark, color: color, size: LammaIconSize.xs),
          const SizedBox(width: LammaSpace.xs),
          Text(label, style: LammaType.labelMd.copyWith(color: c.textPrimary)),
        ],
      ),
    );
  }
}

/// The current question's card over a short stack of the ones still waiting. A new card
/// rises from the stack; the one it replaces slides off toward the end of the reading
/// direction. Reduced motion cross-fades; no motion swaps at once.
class QuestionDeck extends StatelessWidget {
  const QuestionDeck({required this.child, required this.waiting, super.key});

  /// The current card, keyed by its item so a new question animates in.
  final Widget child;

  /// How many open questions wait behind this one (at most two are drawn).
  final int waiting;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    final behind = waiting.clamp(0, 2);
    final away = Directionality.of(context) == TextDirection.rtl ? 1.0 : -1.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var depth = behind; depth >= 1; depth--)
          Positioned.fill(child: _WaitingCard(depth: depth)),
        AnimatedSwitcher(
          duration: motion.structure ? Motion.bouncy : Duration.zero,
          reverseDuration: motion.structure ? Motion.enter : Duration.zero,
          switchInCurve: Motion.emphasized,
          switchOutCurve: Motion.exit,
          layoutBuilder: (current, previous) =>
              Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
          transitionBuilder: (moving, anim) {
            final incoming = moving.key == child.key;
            // The card keeps its raster while it moves and fades: the picture and its
            // shadow are not painted again on every frame of the swap.
            final card = RepaintBoundary(child: moving);
            if (!motion.decor) {
              return IgnorePointer(
                ignoring: !incoming,
                child: FadeTransition(opacity: anim, child: card),
              );
            }
            if (incoming) {
              return AnimatedBuilder(
                animation: anim,
                child: card,
                builder: (_, card) {
                  final t = anim.value;
                  return Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - t)),
                      child: Transform.scale(scale: 0.94 + 0.06 * t, child: card),
                    ),
                  );
                },
              );
            }
            return IgnorePointer(
              child: AnimatedBuilder(
                animation: anim,
                child: card,
                builder: (_, card) {
                  final p = 1 - anim.value;
                  return Opacity(
                    opacity: (1 - p).clamp(0.0, 1.0),
                    child: FractionalTranslation(
                      translation: Offset(away * 0.9 * p, -0.04 * p),
                      child: Transform.rotate(angle: away * 0.14 * p, child: card),
                    ),
                  );
                },
              ),
            );
          },
          child: child,
        ),
      ],
    );
  }
}

/// A blank card peeking out under the current one, a little smaller and lower per [depth].
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({required this.depth});

  final int depth;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Transform.translate(
      offset: Offset(0, 9.0 * depth),
      child: Transform.scale(
        scaleX: 1 - 0.05 * depth,
        alignment: Alignment.bottomCenter,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(c.surface, c.canvas, 0.35 * depth),
            borderRadius: BorderRadius.circular(LammaRadius.xl + context.feel.radiusBoost),
            border: Border.all(color: c.outline),
          ),
        ),
      ),
    );
  }
}

/// Where each question stands: answered right or wrong, waiting, or on screen now. With
/// [onPick], a tap on a waiting one goes to it.
class QuestionDots extends StatelessWidget {
  const QuestionDots({required this.states, required this.current, super.key, this.onPick});

  /// One per question: null while it is open.
  final List<PickState?> states;
  final int current;
  final ValueChanged<int>? onPick;

  /// Past this many questions the dots get too small to read; the HUD counts instead.
  static const int maxShown = 40;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final animate = context.motion.structure;
    return Wrap(
      alignment: WrapAlignment.center,
      runSpacing: 2,
      children: [
        for (var i = 0; i < states.length; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onPick != null && states[i] == null && i != current ? () => onPick!(i) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
              child: AnimatedContainer(
                duration: animate ? Motion.base : Duration.zero,
                curve: Motion.emphasized,
                width: i == current ? 22 : 8,
                height: 8,
                decoration: ShapeDecoration(
                  shape: const StadiumBorder(),
                  color: i == current
                      ? c.saffron
                      : switch (states[i]) {
                          PickState.correct => c.correct,
                          PickState.wrong => c.wrong,
                          PickState.pending => c.textMuted,
                          _ => c.outlineStrong.withValues(alpha: c.outlineStrong.a * 0.55),
                        },
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A typed question's answer on a card that is not taking it: an empty line while still
/// open, then the accepted answer in green, or the right one in rose once it was missed.
class AnswerLine extends StatelessWidget {
  const AnswerLine({required this.text, required this.state, super.key});

  final String? text;
  final PickState state;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final value = text;
    final filled = value != null && value.isNotEmpty;
    final (bg, border, fg) = switch (state) {
      PickState.correct => (c.correctSoft, c.correct, c.correct),
      PickState.wrong => (c.wrongSoft, c.wrong, c.wrong),
      _ => (c.canvas, c.outlineStrong, c.textMuted),
    };
    return AnimatedContainer(
      duration: context.motion.structure ? Motion.base : Duration.zero,
      curve: Motion.emphasized,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(LammaRadius.md + context.feel.radiusBoost),
        border: Border.all(color: border, width: filled ? 2 : 1.2),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (state == PickState.correct || state == PickState.wrong) ...[
            Icon(
              state == PickState.correct ? LammaIcons.check : LammaIcons.close,
              color: fg,
              size: 20,
            ),
            const SizedBox(width: LammaSpace.sm),
          ],
          Flexible(
            child: Text(
              filled ? value : context.l10n.answerFieldHint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: filled
                  ? LammaType.titleMd.copyWith(color: fg)
                  : LammaType.bodyMd.copyWith(color: c.textMuted),
            ),
          ),
        ],
      ),
    );
  }
}
