import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/hud/play_hud.dart';
import '../../quiz/domain/quiz_document.dart';
import '../domain/match_models.dart';

/// Party: the values 1..[count]; spent ones are struck through, the chosen one
/// is filled. Sits beside the answer input and never reads its controller.
class ConfidencePicker extends ConsumerWidget {
  const ConfidencePicker({
    required this.count,
    required this.used,
    required this.picked,
    required this.enabled,
    required this.onPick,
    super.key,
  });

  final int count;
  final List<int> used;
  final int? picked;
  final bool enabled;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.local_fire_department_rounded, size: 18, color: c.saffronText),
              const SizedBox(width: LammaSpace.xs),
              Expanded(
                child: Text(
                  picked == null ? l10n.confidencePoints : l10n.yourPick(picked!),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
          ),
          if (picked == null)
            Text(l10n.pickValueHint, style: LammaType.bodySm.copyWith(color: c.textSecondary)),
          const SizedBox(height: LammaSpace.sm),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var v = 1; v <= count; v++)
                  _PickChip(
                    value: v,
                    used: used.contains(v),
                    picked: picked == v,
                    enabled: enabled && picked == null && !used.contains(v),
                    onTap: () {
                      ref.read(hapticsProvider).tap();
                      ref.read(sfxServiceProvider).play(Sfx.coin, volume: 0.6);
                      onPick(v);
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.value,
    required this.used,
    required this.picked,
    required this.enabled,
    required this.onTap,
  });

  final int value;
  final bool used;
  final bool picked;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fill = picked ? c.saffron : c.surface;
    final border = picked ? c.saffron : (used ? c.outline : c.saffron);
    final text = picked ? c.onSaffron : (used ? c.textMuted : c.saffronText);
    return Squishy(
      enabled: enabled,
      onTap: enabled ? onTap : null,
      semanticLabel: '$value',
      child: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: fill,
          shape: LammaShape.squircle(LammaRadius.sm, side: BorderSide(color: border, width: 1.5)),
        ),
        child: Text(
          '$value',
          style: LammaType.titleMd.copyWith(
            color: text,
            decoration: used && !picked ? TextDecoration.lineThrough : null,
          ),
        ),
      ),
    );
  }
}

/// Chip shown on the finale question: its difficulty and the bet riding on it.
class FinaleBadge extends StatelessWidget {
  const FinaleBadge({required this.difficulty, super.key, this.bet});

  final String? difficulty;
  final int? bet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final tone = c.difficulty(difficulty);
    return GlowCard(
      glow: GlowLevel.soft,
      accent: tone,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          Icon(Icons.emoji_events_rounded, color: tone),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Text(
              '${l10n.finaleTitle} · ${difficultyLabel(l10n, difficulty)}',
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
            ),
          ),
          if (bet != null)
            Text(
              '±$bet',
              style: LammaType.titleMd.copyWith(color: c.coinText),
              textDirection: TextDirection.ltr,
            ),
        ],
      ),
    );
  }
}

String difficultyLabel(L10n l10n, String? wire) => switch (wire) {
  'EASY' => l10n.difficultyEasy,
  'HARD' => l10n.difficultyHard,
  'EXPERT' => l10n.difficultyExpert,
  _ => l10n.difficultyMedium,
};

/// The referee's view of an open question: who has answered, and a button
/// that closes answers early.
class PartyHostQuestion extends StatelessWidget {
  const PartyHostQuestion({
    required this.prompt,
    required this.answered,
    required this.total,
    required this.locked,
    required this.onClose,
    super.key,
    this.finaleBadge,
  });

  final Widget prompt;
  final int answered;
  final int total;
  final bool locked;
  final VoidCallback onClose;
  final Widget? finaleBadge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        ?finaleBadge,
        if (finaleBadge != null) const SizedBox(height: LammaSpace.md),
        prompt,
        const SizedBox(height: LammaSpace.xl),
        Center(
          child: Text(
            l10n.answeredCount(answered, total),
            style: LammaType.displaySm.copyWith(color: c.textPrimary),
          ),
        ),
        const SizedBox(height: LammaSpace.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(LammaRadius.pill),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : answered / total,
            minHeight: 8,
            color: c.saffron,
            backgroundColor: c.surfaceRaised,
          ),
        ),
        const SizedBox(height: LammaSpace.xl),
        LammaButton(
          label: l10n.closeAnswers,
          icon: const Icon(Icons.lock_rounded),
          onPressed: locked ? null : onClose,
        ),
      ],
    );
  }
}

/// One player's line in the review: answer, verdict and the points it moved.
class ReviewRow extends StatelessWidget {
  const ReviewRow({
    required this.name,
    required this.answer,
    required this.isCorrect,
    required this.points,
    super.key,
    this.onFlip,
    this.highlight = false,
  });

  final String name;
  final String answer;
  final bool isCorrect;
  final int points;
  final VoidCallback? onFlip;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final tone = isCorrect ? c.correct : c.wrong;
    final sign = points > 0 ? '+$points' : '$points';
    final row = GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      accent: highlight ? c.saffron : null,
      glow: highlight ? GlowLevel.soft : GlowLevel.none,
      child: Row(
        children: [
          UserAvatar(name: name, size: 36),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: LammaType.labelLg.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  answer,
                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Icon(isCorrect ? Icons.check_circle_rounded : Icons.cancel_rounded, color: tone),
          const SizedBox(width: LammaSpace.xs),
          SizedBox(
            width: 44,
            child: Text(
              sign,
              style: LammaType.titleMd.copyWith(color: tone),
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.end,
            ),
          ),
          if (onFlip != null)
            IconButton(
              tooltip: l10n.flipVerdict,
              onPressed: onFlip,
              icon: Icon(Icons.swap_horiz_rounded, color: c.textSecondary),
            ),
        ],
      ),
    );
    return RepaintBoundary(child: row);
  }
}

/// Party REVEAL: the correct answer, then every player's answer. The referee
/// can flip each verdict and moves on with Next; players wait.
class PartyReviewBody extends StatelessWidget {
  const PartyReviewBody({
    required this.correctCard,
    required this.rows,
    required this.isHost,
    required this.onNext,
    super.key,
    this.prompt,
    this.explanation,
  });

  final Widget? prompt;
  final Widget correctCard;
  final String? explanation;
  final List<Widget> rows;
  final bool isHost;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              ?prompt,
              if (prompt != null) const SizedBox(height: LammaSpace.md),
              correctCard,
              if (explanation != null && explanation!.isNotEmpty) ...[
                const SizedBox(height: LammaSpace.sm),
                Text(explanation!, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
              ],
              const SizedBox(height: LammaSpace.md),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.sm),
                  child: r,
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            0,
            LammaSpace.gutter,
            LammaSpace.sm,
          ),
          child: isHost
              ? LammaButton(
                  label: l10n.nextQuestion,
                  icon: const Icon(Icons.arrow_forward_rounded),
                  onPressed: onNext,
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Mascot(size: 40, mood: MascotMood.thinking),
                    const SizedBox(width: LammaSpace.sm),
                    Flexible(
                      child: Text(
                        l10n.hostReviewing,
                        style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// Party FINALE_VOTE: three difficulties with live tally bars.
class FinaleVoteBody extends StatelessWidget {
  const FinaleVoteBody({
    required this.finale,
    required this.myVote,
    required this.isHost,
    required this.onVote,
    required this.onNext,
    super.key,
  });

  static const options = ['EASY', 'MEDIUM', 'HARD'];

  final FinaleState? finale;
  final String? myVote;
  final bool isHost;
  final ValueChanged<String> onVote;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final f = finale ?? const FinaleState();
    final most = options.fold<int>(0, (m, k) => f.count(k) > m ? f.count(k) : m);
    final animate = context.motion.structure;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        PopIn(
          child: Column(
            children: [
              Icon(Icons.emoji_events_rounded, size: 48, color: c.saffronText),
              const SizedBox(height: LammaSpace.sm),
              Text(
                l10n.finaleTitle,
                style: LammaType.displayMd.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.xs),
              Text(
                l10n.finaleVotePrompt,
                style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        const SizedBox(height: LammaSpace.lg),
        for (final k in options)
          Padding(
            padding: const EdgeInsets.only(bottom: LammaSpace.sm),
            child: Squishy(
              enabled: !isHost,
              onTap: isHost ? null : () => onVote(k),
              child: GlowCard(
                accent: c.difficulty(k),
                glow: myVote == k ? GlowLevel.card : GlowLevel.none,
                padding: const EdgeInsets.all(LammaSpace.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          myVote == k ? Icons.radio_button_checked : Icons.radio_button_off,
                          color: c.difficulty(k),
                        ),
                        const SizedBox(width: LammaSpace.sm),
                        Expanded(
                          child: Text(
                            difficultyLabel(l10n, k),
                            style: LammaType.titleLg.copyWith(color: c.textPrimary),
                          ),
                        ),
                        Text(
                          '${f.count(k)}',
                          style: LammaType.titleMd.copyWith(color: c.textSecondary),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                    const SizedBox(height: LammaSpace.sm),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: most == 0 ? 0 : f.count(k) / most),
                      duration: animate ? Motion.base : Duration.zero,
                      curve: Motion.standard,
                      builder: (_, v, _) => ClipRRect(
                        borderRadius: BorderRadius.circular(LammaRadius.pill),
                        child: LinearProgressIndicator(
                          value: v,
                          minHeight: 6,
                          color: c.difficulty(k),
                          backgroundColor: c.surfaceRaised,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: LammaSpace.sm),
        Center(
          child: Text(
            l10n.votesCount(f.voted, f.total),
            style: LammaType.labelLg.copyWith(color: c.textSecondary),
          ),
        ),
        if (isHost) ...[
          const SizedBox(height: LammaSpace.lg),
          LammaButton(
            label: l10n.closeVote,
            icon: const Icon(Icons.how_to_vote_rounded),
            onPressed: onNext,
          ),
        ],
      ],
    );
  }
}

/// Party FINALE_WAGER: the chosen difficulty and the bet slider.
class FinaleWagerBody extends StatelessWidget {
  const FinaleWagerBody({
    required this.difficulty,
    required this.max,
    required this.score,
    required this.bet,
    required this.isHost,
    required this.onWager,
    required this.onNext,
    super.key,
  });

  final String? difficulty;
  final int max;
  final int score;
  final int? bet;
  final bool isHost;
  final ValueChanged<int> onWager;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        FinaleBadge(difficulty: difficulty),
        const SizedBox(height: LammaSpace.lg),
        if (isHost) ...[
          const Center(child: Mascot(size: 90, mood: MascotMood.thinking)),
          const SizedBox(height: LammaSpace.sm),
          Text(
            l10n.playersBetting,
            style: LammaType.titleMd.copyWith(color: c.textSecondary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.lg),
          LammaButton(
            label: l10n.continuePlaying,
            icon: const Icon(Icons.arrow_forward_rounded),
            onPressed: onNext,
          ),
        ] else if (bet != null)
          PopIn(
            child: Column(
              children: [
                Icon(Icons.lock_rounded, size: 40, color: c.coinText),
                const SizedBox(height: LammaSpace.sm),
                Text(
                  l10n.betLocked(bet!),
                  style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else ...[
          Text(
            l10n.finaleWagerPrompt,
            style: LammaType.titleMd.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.md),
          WagerPicker(
            min: 0,
            max: max,
            score: score,
            confirmLabel: l10n.lockBet,
            onConfirm: onWager,
          ),
        ],
      ],
    );
  }
}

/// A player's answer as text for the review list.
String describeAnswer(MatchItem? item, Map<String, dynamic>? raw, L10n l10n) {
  if (raw == null) return l10n.noAnswer;
  final payload = AnswerPayload.fromJson(raw);
  String? option(String id) {
    for (final o in [...?item?.item.input.options, ...?item?.pool]) {
      if (o.id == id) return o.text;
    }
    return null;
  }

  String? region(String id) {
    for (final r in item?.regions ?? const <Region>[]) {
      if (r.id == id) return r.label;
    }
    return option(id);
  }

  return switch (payload) {
    TextAnswer(:final text) => text,
    OptionAnswer(:final optionId) => option(optionId) ?? optionId,
    TrueFalseAnswer(:final value) => value ? '✓' : '✗',
    RegionAnswer(:final regionId) => region(regionId) ?? regionId,
    OrderAnswer(:final order) => order.map((id) => option(id) ?? id).join(' · '),
    BucketsAnswer(:final assignments) => '${assignments.length}',
    PointAnswer(:final lat, :final lng) => '${lat.toStringAsFixed(1)}, ${lng.toStringAsFixed(1)}',
    EmojiAnswer(:final emoji) => emoji,
    SliderAnswer(:final value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1),
    null => l10n.noAnswer,
  };
}
