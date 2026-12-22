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
import '../data/choice_typing_controller.dart';
import '../domain/answer_payload.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../hud/play_hud.dart';
import '../hud/score_fly.dart';
import '../inputs/discrete_inputs.dart';
import '../inputs/handwriting_input.dart';
import '../inputs/typed_answer_field.dart';
import '../inputs/voice_input.dart';
import '../presentation/review_answer_text.dart';
import '../prompts/prompt_view.dart';
import 'common.dart';
import 'question_deck.dart';

/// One item at a time (MULTIPLE_CHOICE, SLIDESHOW, a CLASSIC quiz of questions, a
/// PICTURE_BOX of choices): the question's card on the deck of those still waiting, the
/// input it asks for under it, and dots for where every question stands. The questions come
/// in order: the dots only show progress, and an answered question stays, with what it says
/// back pinned under the page, until the player moves on.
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

  /// The page shows its end, where the choices are. The answer panel takes room from the
  /// page as it grows, and the page follows only while it was there.
  bool _atEnd = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final p = _scroll.position;
      _atEnd = p.pixels >= p.maxScrollExtent - 1;
    });
  }

  /// Brings the end of the page back into view once the frame has made room for the panel.
  void _showEnd({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final end = _scroll.position.maxScrollExtent;
      if (end <= _scroll.offset) return;
      if (animate && context.motion.structure) {
        _scroll.animateTo(end, duration: Motion.base, curve: Motion.standard);
      } else {
        _scroll.jumpTo(end);
      }
    });
  }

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

  /// The question on screen has its answer, so the panel is up.
  static bool _answered(PlaySessionState s) {
    final cur = s.currentItem;
    return cur != null && s.isAnswered(cur.id);
  }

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
    final answered = ref.watch(provider.select(_answered));
    // The panel comes in under the page: keep the choices and their verdict in view.
    ref.listen(provider.select(_answered), (_, now) {
      if (now) _showEnd(animate: true);
    });
    final typingChoices = ref.watch(choiceTypingControllerProvider);
    if (item == null) return const SizedBox.shrink();
    final waiting = marks.codeUnits.indexed.where((e) => e.$1 != index && e.$2 == 0x6f).length;
    final typed = item.input.kind.isText || (typingChoices && typableChoices(item));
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
    return Column(
      children: [
        if (total > 1 && total <= QuestionDots.maxShown)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            child: RepaintBoundary(
              child: QuestionDots(
                states: [for (final m in marks.codeUnits) _markState(m)],
                current: index,
              ),
            ),
          ),
        Expanded(
          // The play screen leaves the bottom edge to this page: the panel runs down to it,
          // and the page keeps clear of it while there is no panel.
          child: SafeArea(
            top: false,
            left: false,
            right: false,
            bottom: !answered,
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
        ),
        if (answered)
          // The fact arrives a moment after the verdict and makes the panel taller.
          NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              if (_atEnd) _showEnd(animate: false);
              return true;
            },
            child: SizeChangedLayoutNotifier(
              child: AnswerPanel(key: ValueKey(item.id), args: args, item: item),
            ),
          ),
      ],
    );
  }
}

/// What an answered question says back, pinned under the page: the verdict, the right
/// answer after a miss, the fact once the server has sent it, and the way on. Nothing moves
/// until the player taps it.
class AnswerPanel extends ConsumerWidget {
  const AnswerPanel({required this.args, required this.item, super.key});

  final PlayArgs args;
  final QuizItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final motion = context.motion;
    final provider = playSessionProvider(args);
    final answer = ref.answerOf(args, item.id);
    final ends = ref.watch(provider.select((s) => s.nextEndsPlay));
    final doc = ref.watch(provider.select((s) => s.doc));
    if (answer == null) return const SizedBox.shrink();
    final payload = answer.payload;
    final timedOut = answer.correct == false && payload is TextAnswer && payload.text.isEmpty;
    final (IconData? icon, String? verdict, Color tone, Color tint) = switch (answer.correct) {
      true => (LammaIcons.check, l10n.answerRight, c.correct, c.correctSoft),
      false => (
        LammaIcons.close,
        answer.passed
            ? l10n.answerPassed
            : timedOut
            ? l10n.timeUp
            : l10n.answerWrong,
        c.wrong,
        c.wrongSoft,
      ),
      null => (null, null, c.textSecondary, c.surfaceRaised),
    };
    // The two tiles of a true/false question already say which one was right.
    final right = answer.correct == false && item.input.kind != InputKind.trueFalse
        ? ReviewAnswerText(
            item: item,
            doc: doc,
            trueLabel: l10n.answerTrue,
            falseLabel: l10n.answerFalse,
            position: l10n.orderPosition,
          ).right(answer.reveal)
        : null;
    final fact = answer.explanation;
    final radius = Radius.circular(LammaRadius.xl + context.feel.radiusBoost);
    final panel = DecoratedBox(
      decoration: BoxDecoration(
        color: Color.alphaBlend(tint, c.surface),
        borderRadius: BorderRadius.vertical(top: radius),
      ),
      child: SafeArea(
        top: false,
        left: false,
        right: false,
        minimum: const EdgeInsets.only(bottom: LammaSpace.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.lg,
            LammaSpace.gutter,
            0,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (verdict != null)
                // Read out as it lands: the colour and the mark say nothing to a screen reader.
                Semantics(
                  liveRegion: true,
                  child: Row(
                    children: [
                      Icon(icon, color: tone, size: LammaIconSize.lg),
                      const SizedBox(width: LammaSpace.sm),
                      Expanded(
                        child: Text(verdict, style: LammaType.titleLg.copyWith(color: tone)),
                      ),
                    ],
                  ),
                ),
              if (right != null) ...[
                const SizedBox(height: LammaSpace.xs),
                EmojiText(
                  l10n.rightAnswerIs(right),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                ),
              ],
              AnimatedSize(
                duration: motion.structure ? Motion.base : Duration.zero,
                curve: Motion.emphasized,
                alignment: Alignment.topCenter,
                child: fact == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.only(top: LammaSpace.md),
                        child: _Fact(text: fact),
                      ),
              ),
              const SizedBox(height: LammaSpace.md),
              LammaButton(
                key: AnswerPanel.nextKey,
                label: ends ? l10n.seeResult : l10n.next,
                trailing: const Icon(LammaIcons.arrowForward),
                onPressed: ref.read(provider.notifier).nextItem,
              ),
            ],
          ),
        ),
      ),
    );
    if (!motion.structure) return panel;
    // Comes up once with the answer; nothing in it moves after that but the fact arriving.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.enter,
      curve: Motion.emphasized,
      builder: (context, t, child) => FractionalTranslation(
        translation: Offset(0, (1 - t) * 0.25),
        child: Opacity(opacity: t, child: child),
      ),
      child: panel,
    );
  }

  /// The way on, for tests and the walk-through driver.
  static const nextKey = ValueKey('play-next');
}

/// The fact of an answered question, on paper so it reads as text and not as a verdict.
class _Fact extends StatelessWidget {
  const _Fact({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return GlowCard(
      padding: const EdgeInsets.all(LammaSpace.md),
      radius: LammaRadius.md,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const LammaEmoji('💡', size: LammaIconSize.md),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: EmojiText(text, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
          ),
        ],
      ),
    );
  }
}

/// The question's card: emblem, number, level, prompt, and for a typed question (or a choice
/// question the player types) the field the answer is typed in, then the answer, and the hint.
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
    final pictureBox = card?.format == QuizFormat.pictureBox;
    final hintsAllowed = ref.watch(provider.select((s) => s.hintsAllowed));
    final hintDelay = ref.watch(
      provider.select((s) => s.rules.hints == HintsKind.afterSeconds ? s.rules.hintDelaySec : 0),
    );
    final revealed = ref.watch(provider.select((s) => s.hintsRevealed.contains(item.id)));
    // A picture box keeps each clue's picture back as its reward: it shows once answered.
    final promptMedia =
        item.prompt.mediaId ??
        (slideshow ? item.mediaId : null) ??
        (pictureBox ? answer?.revealMediaId : null);
    final mediaUrl = ref.mediaUrl(
      args,
      promptMedia,
      audio: item.prompt.kind == PromptKind.audio || item.prompt.kind == PromptKind.tts,
    );
    final choice = typableChoices(item) && ref.watch(choiceTypingControllerProvider);
    final typed = item.input.kind.isText || choice;
    final typedText = answer?.typed ?? answer?.payload.toJson()['text'] as String?;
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
      icon: card?.icon,
      hue: card?.hue,
      difficulty: item.difficulty,
      prompt: promptMedia != null && item.prompt.kind == PromptKind.text
          ? PromptView(
              prompt: item.prompt.copyWith(kind: PromptKind.image, mediaId: promptMedia),
              mediaUrl: mediaUrl,
              mediaCredit: ref.mediaCredit(args, promptMedia),
            )
          : typed && item.prompt.kind == PromptKind.image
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
                    choice: choice,
                    answered: answer != null ? AnswerLine(text: typedText, state: state) : null,
                  )
                else if (typed)
                  AnswerLine(text: typedText, state: state),
                if (typed && hint != null) const SizedBox(height: LammaSpace.md),
                if (hint != null) Center(child: hint),
              ],
            )
          : null,
    );
  }
}

/// A typed question's answer, typed on its card: the field, a way to write or say it when
/// the quiz allows, and «معرفش». A [choice] question typed is judged when sent instead, and
/// its way out is back to the choices. Once answered the result takes the field's place,
/// and the field stays in the tree out of sight so the keyboard is still up for the next
/// question.
class _CardAnswerField extends ConsumerWidget {
  const _CardAnswerField({
    required this.args,
    required this.field,
    required this.typing,
    required this.choice,
    required this.answered,
  });

  final PlayArgs args;
  final GlobalKey<TypedAnswerFieldState> field;
  final ValueNotifier<bool> typing;
  final bool choice;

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
        !choice &&
        ref.watch(flagProvider(FlagKeys.handwritingInput)) &&
        allowed.contains(InputKind.handwriting);
    final voice =
        !choice &&
        ref.watch(flagProvider(FlagKeys.voiceInput)) &&
        allowed.contains(InputKind.voice);
    final row = Row(
      children: [
        Expanded(
          child: Focus(
            skipTraversal: true,
            canRequestFocus: false,
            onFocusChange: (has) => typing.value = has,
            child: TypedAnswerField(
              key: field,
              hint: choice ? l10n.typeChoiceHint : l10n.answerFieldHint,
              textDirection: AppLocale.directionFor(lang),
              onText: choice ? notifier.typeChoice : (text) => notifier.answerTyped(text),
              onSubmitMiss: explicit && !choice ? notifier.submitTypedMiss : null,
              onSend: choice ? notifier.sendTypedChoice : null,
              onPending: notifier.setPendingText,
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
        if (!choice)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(top: LammaSpace.sm),
              child: PassQuestionButton(args: args),
            ),
          ),
      ],
    );
  }
}

/// The input under the card for choices, true/false, sliders and emoji, and the way between
/// picking a choice and typing it. A typed question, and a choice question typed, answer on
/// the card.
class _Input extends ConsumerWidget {
  const _Input({required this.args, required this.item, super.key});

  final PlayArgs args;
  final QuizItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

    final typable = typableChoices(item);
    final typingChoices = typable && ref.watch(choiceTypingControllerProvider);
    // Open questions only: an answered one has nothing left to switch.
    final way = typable && answer == null
        ? Padding(
            padding: const EdgeInsets.only(top: LammaSpace.md),
            child: Center(child: AnswerWaySwitch(typing: typingChoices)),
          )
        : null;
    if (typingChoices) return way ?? const SizedBox.shrink();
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
        onChanged: (v) => notifier.setPending(item.id, SliderAnswer(v)),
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
    if (input == null) return const SizedBox.shrink();
    if (way == null) return input;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [input, way],
    );
  }
}

/// Between picking a choice and typing the answer: [typing] says which way the question is
/// answered now, and the button offers the other. The pick stays for the next questions.
class AnswerWaySwitch extends ConsumerWidget {
  const AnswerWaySwitch({required this.typing, super.key});

  final bool typing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return LammaButton(
      key: typing ? choicesKey : typeKey,
      label: typing ? l10n.showTheChoices : l10n.typeTheAnswer,
      icon: Icon(typing ? LammaIcons.listChecks : LammaIcons.keyboard),
      kind: LammaButtonKind.ghost,
      size: LammaButtonSize.md,
      expand: false,
      onPressed: () => ref.read(choiceTypingControllerProvider.notifier).set(typing: !typing),
    );
  }

  /// To typing, and back to the choices: for tests and the walk-through driver.
  static const typeKey = ValueKey('answer-type');
  static const choicesKey = ValueKey('answer-choices');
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

/// «معرفش» on an open typed question of a paged quiz: the question counts as a miss and
/// shows its answer, so nothing is skipped for later. Shows nothing otherwise; an answered
/// question's way on is in its [AnswerPanel].
class PassQuestionButton extends ConsumerWidget {
  const PassQuestionButton({required this.args, super.key});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = playSessionProvider(args);
    final show = ref.watch(
      provider.select((s) {
        final item = s.currentItem;
        return s.isPaged && item != null && !s.isAnswered(item.id) && item.input.kind.isText;
      }),
    );
    if (!show) return const SizedBox.shrink();
    return LammaButton(
      key: passKey,
      label: context.l10n.passQuestion,
      kind: LammaButtonKind.secondary,
      size: LammaButtonSize.md,
      expand: false,
      onPressed: ref.read(provider.notifier).passItem,
    );
  }

  static const passKey = ValueKey('play-pass');
}
