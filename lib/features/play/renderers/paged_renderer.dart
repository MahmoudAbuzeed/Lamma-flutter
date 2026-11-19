import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../hud/play_hud.dart';
import '../hud/score_fly.dart';
import '../inputs/discrete_inputs.dart';
import '../prompts/prompt_view.dart';
import 'common.dart';

/// MULTIPLE_CHOICE and SLIDESHOW: one item at a time with the input that the
/// item asks for. The session advances the index after each answer.
class PagedRenderer extends ConsumerStatefulWidget {
  const PagedRenderer({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<PagedRenderer> createState() => _PagedRendererState();
}

class _PagedRendererState extends ConsumerState<PagedRenderer> {
  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final index = ref.watch(playSessionProvider(args).select((s) => s.currentIndex));
    final item = ref.watch(playSessionProvider(args).select((s) => s.currentItem));
    final total = ref.watch(playSessionProvider(args).select((s) => s.items.length));
    final shuffle = ref.watch(
      playSessionProvider(args)
          .select((s) => (s.doc?.settings.shuffleOptions ?? true) ? s.seed : null),
    );
    final isSlideshow = ref.watch(
      playSessionProvider(args).select((s) => s.detail?.card.format == QuizFormat.slideshow),
    );
    final typed = ref.watch(
      playSessionProvider(args).select((s) => s.currentItem?.input.kind.isText ?? false),
    );
    final revealing = ref.watch(playSessionProvider(args).select((s) => s.isRevealing));
    if (item == null) return const SizedBox.shrink();
    // A tap anywhere on an answered page ends the reveal hold early; answered tiles have no
    // tap of their own, so it falls through to here.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: revealing ? ref.read(playSessionProvider(args).notifier).skipReveal : null,
      // Typed items cross-fade: the keyboard never shares a frame with a perspective layer.
      child: FlipSwitcher(
        duration: Motion.enter,
        flip: !typed,
        child: _Page(
          key: ValueKey(item.id),
          args: args,
          item: item,
          index: index,
          total: total,
          shuffleSeed: shuffle,
          slideshow: isSlideshow,
        ),
      ),
    );
  }
}

class _Page extends ConsumerWidget {
  const _Page({
    required this.args,
    required this.item,
    required this.index,
    required this.total,
    required this.shuffleSeed,
    required this.slideshow,
    super.key,
  });

  final PlayArgs args;
  final QuizItem item;
  final int index;
  final int total;
  final int? shuffleSeed;
  final bool slideshow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final notifier = ref.read(playSessionProvider(args).notifier);
    final answer = ref.answerOf(args, item.id);
    final state = pickStateOf(answer);
    final hintsAllowed = ref.watch(playSessionProvider(args).select((s) => s.hintsAllowed));
    final hintDelay = ref.watch(
      playSessionProvider(args)
          .select((s) => s.rules.hints == HintsKind.afterSeconds ? s.rules.hintDelaySec : 0),
    );
    final revealed = ref.watch(
      playSessionProvider(args).select((s) => s.hintsRevealed.contains(item.id)),
    );
    final mediaUrl = ref.mediaUrl(
      args,
      item.prompt.mediaId ?? (slideshow ? item.mediaId : null),
      audio: item.prompt.kind == PromptKind.audio || item.prompt.kind == PromptKind.tts,
    );
    // Records the answer, plays the cue and sends "+N" flying from where the finger was.
    void answerAt(AnswerPayload payload, Offset origin) {
      final correct = notifier.answer(item.id, payload);
      playFeedback(ref, correct);
      if (correct == true) ScoreFly.run(context, ref, args, itemId: item.id, from: origin);
    }

    Widget input;
    switch (item.input.kind) {
      case InputKind.mcq:
        input = McqOptions(
          options: item.input.options ?? const [],
          picked: answer?.payload is OptionAnswer
              ? (answer!.payload as OptionAnswer).optionId
              : null,
          pickState: state,
          correctId: answer?.reveal?.optionId,
          shuffleSeed: shuffleSeed,
          mediaUrl: (id) => ref.mediaUrl(args, id),
          onPick: (o) => answerAt(OptionAnswer(o.id), Offset.zero),
          onPickAt: (o, origin) => answerAt(OptionAnswer(o.id), origin),
        );
      case InputKind.trueFalse:
        input = TrueFalseInput(
          picked: answer?.payload is TrueFalseAnswer
              ? (answer!.payload as TrueFalseAnswer).value
              : null,
          pickState: state,
          onPick: (v) => answerAt(TrueFalseAnswer(v), Offset.zero),
          onPickAt: (v, origin) => answerAt(TrueFalseAnswer(v), origin),
        );
      case InputKind.slider:
        input = SliderInput(
          range: item.input.range ?? const SliderRange(min: 0, max: 100),
          answered: answer != null,
          closeness: answer?.closeness,
          revealValue: (answer?.reveal?.value as num?)?.toDouble(),
          onSubmit: (v) => answerAt(SliderAnswer(v), Offset.zero),
          onSubmitAt: (v, origin) => answerAt(SliderAnswer(v), origin),
        );
      case InputKind.emoji:
        input = EmojiInput(
          options: item.input.emojiOptions ?? const [],
          picked: answer?.payload is EmojiAnswer ? (answer!.payload as EmojiAnswer).emoji : null,
          pickState: state,
          onPick: (e) => answerAt(EmojiAnswer(e), Offset.zero),
          onPickAt: (e, origin) => answerAt(EmojiAnswer(e), origin),
        );
      case InputKind.typed:
      case InputKind.handwriting:
      case InputKind.voice:
        // The dock below the renderer handles typing; show the slot here.
        input = Center(
          child: AnswerSlot(text: answer?.payload.toJson()['text'] as String?, state: state),
        );
      default:
        input = InputComingSoon(label: item.input.kind.wire);
    }
    return ListView(
      key: PageStorageKey(item.id),
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        Text(
          '${index + 1} / $total',
          style: LammaType.labelMd.copyWith(color: c.textMuted),
          textAlign: TextAlign.center,
          textDirection: TextDirection.ltr,
        ),
        const SizedBox(height: LammaSpace.sm),
        PopIn(
          child: PromptView(prompt: item.prompt, mediaUrl: mediaUrl),
        ),
        const SizedBox(height: LammaSpace.sm),
        if (hintsAllowed && item.hint != null)
          Center(
            child: HintPill(
              hint: item.hint!,
              revealed: revealed,
              delay: Duration(seconds: hintDelay),
              onReveal: () => notifier.revealHint(item.id),
            ),
          ),
        const SizedBox(height: LammaSpace.lg),
        input,
        if (answer != null && state == PickState.wrong && item.explanation != null) ...[
          const SizedBox(height: 10),
          Text(item.explanation!, style: LammaType.bodySm.copyWith(color: c.textSecondary)),
        ],
        if (answer != null &&
            !ref.watch(
              playSessionProvider(args)
                  .select((s) => s.rules.order == OrderKind.forced || s.allAnswered),
            )) ...[
          const SizedBox(height: LammaSpace.md),
          TextButton(
            onPressed: () {
              final s = ref.read(playSessionProvider(args));
              final next = s.items.indexWhere((i) => !s.isAnswered(i.id));
              if (next >= 0) notifier.itemShown(next);
            },
            child: Text(context.l10n.next),
          ),
        ],
      ],
    );
  }
}
