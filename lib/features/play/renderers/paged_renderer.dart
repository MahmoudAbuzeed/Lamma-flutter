import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/quiz_style.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../hud/play_hud.dart';
import '../hud/score_fly.dart';
import '../inputs/discrete_inputs.dart';
import '../inputs/handwriting_input.dart';
import '../inputs/typed_answer_field.dart';
import '../inputs/voice_input.dart';
import '../prompts/prompt_view.dart';
import 'common.dart';
import 'question_deck.dart';

/// One item at a time (MULTIPLE_CHOICE, SLIDESHOW, a CLASSIC quiz of questions): the
/// question's card on the deck of those still waiting, the input it asks for under it, and
/// dots for where every question stands. The session moves on after each answer.
class PagedRenderer extends ConsumerStatefulWidget {
  const PagedRenderer({required this.args, super.key});

  final PlayArgs args;

  @override
  ConsumerState<PagedRenderer> createState() => _PagedRendererState();
}

class _PagedRendererState extends ConsumerState<PagedRenderer> {
  final _scroll = ScrollController();

  /// The one answer field of a typed question. It moves to the next typed card with its
  /// state, so the keyboard stays up from one question to the next.
  final _field = GlobalKey<TypedAnswerFieldState>();

  /// The answer field has the keyboard: the card's picture makes room for it.
  final _typing = ValueNotifier<bool>(false);

  @override
  void dispose() {
    _scroll.dispose();
    _typing.dispose();
    super.dispose();
  }

  /// One letter per item for the dots: c(orrect), w(rong), p(ending) or o(pen). A string
  /// so the selector compares by value.
  static String _marks(PlaySessionState s) => String.fromCharCodes([
    for (final i in s.items)
      switch (s.answers[i.id]) {
        null => 0x6f,
        final a when a.correct == true => 0x63,
        final a when a.correct == false => 0x77,
        _ => 0x70,
      },
  ]);

  static PickState? _markState(int code) => switch (code) {
    0x63 => PickState.correct,
    0x77 => PickState.wrong,
    0x70 => PickState.pending,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final provider = playSessionProvider(args);
    ref.listen(provider.select((s) => s.currentIndex), (_, _) {
      if (_scroll.hasClients && _scroll.offset > 0) {
        _scroll.animateTo(0, duration: Motion.base, curve: Motion.standard);
      }
    });
    final index = ref.watch(provider.select((s) => s.currentIndex));
    final item = ref.watch(provider.select((s) => s.currentItem));
    final total = ref.watch(provider.select((s) => s.items.length));
    final marks = ref.watch(provider.select(_marks));
    final free = ref.watch(provider.select((s) => s.rules.order != OrderKind.forced));
    final revealing = ref.watch(provider.select((s) => s.isRevealing));
    if (item == null) return const SizedBox.shrink();
    final notifier = ref.read(provider.notifier);
    final waiting = marks.codeUnits.indexed.where((e) => e.$1 != index && e.$2 == 0x6f).length;
    // A tap anywhere on an answered page ends the reveal hold early; answered tiles have no
    // tap of their own, so it falls through to here.
    final typed = item.input.kind.isText;
    final deck = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        RepaintBoundary(
          child: QuestionDeck(
            waiting: waiting,
            child: _Card(
              key: ValueKey(item.id),
              args: args,
              item: item,
              index: index,
              field: _field,
              typing: _typing,
            ),
          ),
        ),
        // Room for the waiting cards that peek out under the deck.
        const SizedBox(height: LammaSpace.xl + 18),
        _InputSwap(
          child: _Input(key: ValueKey(item.id), args: args, item: item),
        ),
      ],
    );
    // A tap anywhere on an answered page ends the reveal hold early; answered tiles have no
    // tap of their own, so it falls through to here.
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: revealing ? notifier.skipReveal : null,
      child: Column(
        children: [
          if (total > 1 && total <= QuestionDots.maxShown)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
              child: RepaintBoundary(
                child: QuestionDots(
                  states: [for (final m in marks.codeUnits) _markState(m)],
                  current: index,
                  onPick: free ? notifier.itemShown : null,
                ),
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                const pad = EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  LammaSpace.sm,
                  LammaSpace.gutter,
                  LammaSpace.xxl,
                );
                // A typed question has nothing under its card, so the card sits a little
                // above the middle of the free space instead of under the dots.
                return SingleChildScrollView(
                  controller: _scroll,
                  padding: pad,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (box.maxHeight - pad.vertical).clamp(0, double.infinity),
                    ),
                    child: Align(
                      alignment: typed ? const Alignment(0, -0.45) : Alignment.topCenter,
                      child: deck,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// The question's card: emblem, number, level, prompt, and for a typed question the field
/// the answer is typed in, then the answer, and the hint.
class _Card extends ConsumerWidget {
  const _Card({
    required this.args,
    required this.item,
    required this.index,
    required this.field,
    required this.typing,
    super.key,
  });

  final PlayArgs args;
  final QuizItem item;
  final int index;
  final GlobalKey<TypedAnswerFieldState> field;
  final ValueNotifier<bool> typing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = playSessionProvider(args);
    final notifier = ref.read(provider.notifier);
    final answer = ref.answerOf(args, item.id);
    final state = pickStateOf(answer);
    final total = ref.watch(provider.select((s) => s.items.length));
    final card = ref.watch(provider.select((s) => s.detail?.card));
    final slideshow = card?.format == QuizFormat.slideshow;
    final hintsAllowed = ref.watch(provider.select((s) => s.hintsAllowed));
    final hintDelay = ref.watch(
      provider.select((s) => s.rules.hints == HintsKind.afterSeconds ? s.rules.hintDelaySec : 0),
    );
    final revealed = ref.watch(provider.select((s) => s.hintsRevealed.contains(item.id)));
    final promptMedia = item.prompt.mediaId ?? (slideshow ? item.mediaId : null);
    final mediaUrl = ref.mediaUrl(
      args,
      promptMedia,
      audio: item.prompt.kind == PromptKind.audio || item.prompt.kind == PromptKind.tts,
    );
    final typed = item.input.kind.isText;
    // Only the card on top holds the field; one leaving shows what was answered.
    final current = ref.watch(provider.select((s) => s.currentItem?.id == item.id));
    final hint = hintsAllowed && item.hint != null
        ? HintPill(
            hint: item.hint!,
            revealed: revealed,
            delay: Duration(seconds: hintDelay),
            onReveal: () => notifier.revealHint(item.id),
          )
        : null;
    return QuestionCard(
      number: index + 1,
      total: total,
      state: state,
      art: card?.art,
      hue: card?.hue,
      difficulty: item.difficulty,
      prompt: typed && item.prompt.kind == PromptKind.image
          ? ValueListenableBuilder<bool>(
              valueListenable: typing,
              builder: (context, up, _) => TweenAnimationBuilder<double>(
                tween: Tween(end: up ? 150 : 220),
                duration: context.motion.structure ? Motion.base : Duration.zero,
                curve: Motion.standard,
                builder: (context, height, _) => PromptView(
                  prompt: item.prompt,
                  mediaUrl: mediaUrl,
                  mediaCredit: ref.mediaCredit(args, promptMedia),
                  mediaHeight: height,
                ),
              ),
            )
          : PromptView(
              prompt: item.prompt,
              mediaUrl: mediaUrl,
              mediaCredit: ref.mediaCredit(args, promptMedia),
            ),
      footer: typed || hint != null
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (typed && current)
                  _CardAnswerField(
                    args: args,
                    field: field,
                    typing: typing,
                    answered: answer != null
                        ? AnswerLine(text: answer.payload.toJson()['text'] as String?, state: state)
                        : null,
                  )
                else if (typed)
                  AnswerLine(text: answer?.payload.toJson()['text'] as String?, state: state),
                if (typed && hint != null) const SizedBox(height: LammaSpace.md),
                if (hint != null) Center(child: hint),
              ],
            )
          : null,
    );
  }
}

/// A typed question's answer, typed on its card: the field, a way to write or say it when
/// the quiz allows, and «عدّي». Once answered the result takes the field's place, and the
/// field stays in the tree out of sight so the keyboard is still up for the next question.
class _CardAnswerField extends ConsumerWidget {
  const _CardAnswerField({
    required this.args,
    required this.field,
    required this.typing,
    required this.answered,
  });

  final PlayArgs args;
  final GlobalKey<TypedAnswerFieldState> field;
  final ValueNotifier<bool> typing;

  /// The result, once the question is answered.
  final Widget? answered;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = playSessionProvider(args);
    final notifier = ref.read(provider.notifier);
    final explicit = ref.watch(
      provider.select((s) => s.rules.minefield.enabled || s.rules.suddenDeath),
    );
    final lang = ref.watch(provider.select((s) => s.detail?.card.lang ?? 'ar-EG'));
    final allowed = ref.watch(
      provider.select((s) => s.doc?.settings.allowedInputs ?? const <InputKind>[]),
    );
    final handwriting =
        ref.watch(flagProvider(FlagKeys.handwritingInput)) &&
        allowed.contains(InputKind.handwriting);
    final voice = ref.watch(flagProvider(FlagKeys.voiceInput)) && allowed.contains(InputKind.voice);
    final row = Row(
      children: [
        Expanded(
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (has) => typing.value = has,
            child: TypedAnswerField(
              key: field,
              hint: l10n.answerFieldHint,
              textDirection: AppLocale.directionFor(lang),
              onText: (text) => notifier.answerTyped(text),
              onSubmitMiss: explicit ? notifier.submitTypedMiss : null,
            ),
          ),
        ),
        if (handwriting)
          IconButton(
            tooltip: l10n.answerByHand,
            icon: const Icon(LammaIcons.draw),
            onPressed: () => showHandwritingInput(
              context,
              lang: lang,
              quizId: args.quizId,
              onCandidate: notifier.answerTyped,
            ),
          ),
        if (voice)
          IconButton(
            tooltip: l10n.answerByVoice,
            icon: const Icon(LammaIcons.mic),
            onPressed: () => showVoiceInput(
              context,
              lang: lang,
              quizId: args.quizId,
              onCandidate: notifier.answerTyped,
            ),
          ),
      ],
    );
    final result = answered;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (result != null) ...[result, Offstage(child: row)] else row,
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsets.only(top: LammaSpace.sm),
            child: NextQuestionButton(args: args),
          ),
        ),
      ],
    );
  }
}

/// The input under the card for choices, true/false, sliders and emoji, then the
/// explanation of a wrong answer and the next button. A typed question answers on its card,
/// which carries its own next button.
class _Input extends ConsumerWidget {
  const _Input({required this.args, required this.item, super.key});

  final PlayArgs args;
  final QuizItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final provider = playSessionProvider(args);
    final notifier = ref.read(provider.notifier);
    final answer = ref.answerOf(args, item.id);
    final state = pickStateOf(answer);
    final shuffleSeed = ref.watch(
      provider.select((s) => (s.doc?.settings.shuffleOptions ?? true) ? s.seed : null),
    );
    // Records the answer, plays the cue and sends "+N" flying from where the finger was.
    void answerAt(AnswerPayload payload, Offset origin) {
      final correct = notifier.answer(item.id, payload);
      playFeedback(ref, correct, at: context);
      if (correct == true) ScoreFly.run(context, ref, args, itemId: item.id, from: origin);
    }

    final Widget? input = switch (item.input.kind) {
      InputKind.mcq => McqOptions(
        options: item.input.options ?? const [],
        picked: answer?.payload is OptionAnswer ? (answer!.payload as OptionAnswer).optionId : null,
        pickState: state,
        correctId: answer?.reveal?.optionId,
        shuffleSeed: shuffleSeed,
        mediaUrl: (id) => ref.mediaUrl(args, id),
        onPick: (o) => answerAt(OptionAnswer(o.id), Offset.zero),
        onPickAt: (o, origin) => answerAt(OptionAnswer(o.id), origin),
      ),
      InputKind.trueFalse => TrueFalseInput(
        picked: answer?.payload is TrueFalseAnswer
            ? (answer!.payload as TrueFalseAnswer).value
            : null,
        pickState: state,
        onPick: (v) => answerAt(TrueFalseAnswer(v), Offset.zero),
        onPickAt: (v, origin) => answerAt(TrueFalseAnswer(v), origin),
      ),
      InputKind.slider => SliderInput(
        range: item.input.range ?? const SliderRange(min: 0, max: 100),
        answered: answer != null,
        closeness: answer?.closeness,
        revealValue: (answer?.reveal?.value as num?)?.toDouble(),
        onSubmit: (v) => answerAt(SliderAnswer(v), Offset.zero),
        onSubmitAt: (v, origin) => answerAt(SliderAnswer(v), origin),
      ),
      InputKind.emoji => EmojiInput(
        options: item.input.emojiOptions ?? const [],
        picked: answer?.payload is EmojiAnswer ? (answer!.payload as EmojiAnswer).emoji : null,
        pickState: state,
        onPick: (e) => answerAt(EmojiAnswer(e), Offset.zero),
        onPickAt: (e, origin) => answerAt(EmojiAnswer(e), origin),
      ),
      InputKind.typed || InputKind.handwriting || InputKind.voice => null,
      _ => InputComingSoon(label: item.input.kind.wire),
    };
    final typed = item.input.kind.isText;
    // A false statement is never set right by a right "false": its explanation is the fact.
    final falseStatement = switch ((answer?.reveal?.value, answer?.payload, answer?.correct)) {
      (final bool truth, _, _) => !truth,
      (_, TrueFalseAnswer(:final value), final bool ok) => ok != value,
      _ => false,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?input,
        if (answer != null &&
            (state == PickState.wrong || falseStatement) &&
            item.explanation != null) ...[
          const SizedBox(height: LammaSpace.md),
          GlowCard(
            padding: const EdgeInsets.all(LammaSpace.md),
            child: Text(
              item.explanation!,
              style: LammaType.bodySm.copyWith(color: c.textSecondary),
            ),
          ),
        ],
        if (!typed) ...[
          const SizedBox(height: LammaSpace.lg),
          Center(child: NextQuestionButton(args: args)),
        ],
      ],
    );
  }
}

/// The input of a new question rises in under its card; the old one fades out and takes no
/// taps while it goes.
class _InputSwap extends StatelessWidget {
  const _InputSwap({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    return AnimatedSwitcher(
      duration: motion.structure ? Motion.enter : Duration.zero,
      reverseDuration: motion.structure ? Motion.fast : Duration.zero,
      switchInCurve: Motion.emphasized,
      layoutBuilder: (current, previous) =>
          Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
      transitionBuilder: (input, anim) {
        final incoming = input.key == child.key;
        final faded = FadeTransition(opacity: anim, child: input);
        if (!incoming) return IgnorePointer(child: faded);
        if (!motion.decor) return faded;
        return SlideTransition(
          position: Tween(begin: const Offset(0, 0.08), end: Offset.zero).animate(anim),
          child: faded,
        );
      },
      child: child,
    );
  }
}

/// A paged quiz's way on: «كمّل» after an answer while other questions are open (it also
/// ends the reveal hold), «عدّي» on an open typed question when the order is free and
/// another one waits. Shows nothing otherwise.
class NextQuestionButton extends ConsumerWidget {
  const NextQuestionButton({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = playSessionProvider(args);
    final (show, answered) = ref.watch(
      provider.select((s) {
        final item = s.currentItem;
        if (item == null) return (false, false);
        final answered = s.isAnswered(item.id);
        final forced = s.rules.order == OrderKind.forced;
        final othersOpen = s.items.any((i) => i.id != item.id && !s.isAnswered(i.id));
        if (!othersOpen || forced) return (false, answered);
        return (answered || item.input.kind.isText, answered);
      }),
    );
    if (!show) return const SizedBox.shrink();
    final l10n = context.l10n;
    return LammaButton(
      label: answered ? l10n.next : l10n.skip,
      kind: answered ? LammaButtonKind.primary : LammaButtonKind.secondary,
      size: LammaButtonSize.md,
      expand: false,
      trailing: const Icon(LammaIcons.arrowForward),
      onPressed: ref.read(provider.notifier).nextItem,
    );
  }
}
