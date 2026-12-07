import 'dart:math' as math;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../quiz/domain/quiz_document.dart';

/// Feedback state of one option after it was picked.
///
/// [selected] is a pick the player can still change: a party answer before it is sent.
enum PickState { none, correct, wrong, pending, selected }

/// Plays the hit/miss feedback for a discrete answer; a hit twinkles from [at] when the look
/// asks for it.
void playFeedback(WidgetRef ref, bool? correct, {BuildContext? at}) {
  if (correct == true) {
    ref.read(hapticsProvider).correct();
    ref.read(sfxServiceProvider).play(Sfx.correct);
    if (at != null) SparkleBurst.fromWidget(at);
  } else if (correct == false) {
    ref.read(hapticsProvider).wrong();
    ref.read(sfxServiceProvider).play(Sfx.wrong);
  } else {
    ref.read(hapticsProvider).tap();
  }
}

/// 2×2 grid (or a column for long labels / media) of option tiles.
class McqOptions extends StatelessWidget {
  const McqOptions({
    required this.options,
    required this.onPick,
    required this.picked,
    required this.pickState,
    super.key,
    this.correctId,
    this.mediaUrl,
    this.shuffleSeed,
    this.onPickAt,
    this.canRepick = false,
  });

  final List<Option> options;
  final ValueChanged<Option> onPick;

  /// The options stay tappable after a pick, so the player can change it.
  final bool canRepick;

  /// Takes the pick instead of [onPick], with the tile's global centre so feedback can fly
  /// from where the finger was.
  final void Function(Option option, Offset origin)? onPickAt;
  final String? picked;
  final PickState pickState;

  /// Known after a reveal; highlights the right answer when the pick was wrong.
  final String? correctId;
  final String? Function(String mediaId)? mediaUrl;
  final int? shuffleSeed;

  @override
  Widget build(BuildContext context) {
    final list = List<Option>.of(options);
    if (shuffleSeed != null) list.shuffle(math.Random(shuffleSeed));
    final hasMedia = list.any((o) => o.mediaId != null);
    final long = list.any((o) => (o.text?.length ?? 0) > 28);
    // An odd count in two columns leaves a hole: words stack, three pictures share a row.
    final stacked = long || hasMedia && list.length > 4 || !hasMedia && list.length.isOdd;
    final tiles = [
      for (final (i, o) in list.indexed)
        StaggerIn(
          index: i,
          child: _OptionTile(
            option: o,
            state: picked == o.id
                ? pickState
                : (correctId == o.id && pickState == PickState.wrong
                      ? PickState.correct
                      : PickState.none),
            onPick: picked == null || canRepick
                ? (origin) => onPickAt == null ? onPick(o) : onPickAt!(o, origin)
                : null,
            imageUrl: o.mediaId == null ? null : mediaUrl?.call(o.mediaId!),
            tall: hasMedia,
            stacked: stacked,
          ),
        ),
    ];
    if (stacked) {
      return Column(
        children: [
          for (final t in tiles) Padding(padding: const EdgeInsets.only(bottom: 10), child: t),
        ],
      );
    }
    return GridView.count(
      crossAxisCount: hasMedia && list.length == 3 ? 3 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: hasMedia ? 1 : 1.9,
      children: tiles,
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.option,
    required this.state,
    required this.onPick,
    this.imageUrl,
    this.tall = false,
    this.stacked = false,
  });

  final Option option;
  final PickState state;
  final void Function(Offset origin)? onPick;
  final String? imageUrl;
  final bool tall;

  /// One tile per row, as tall as its content, instead of a cell of the grid.
  final bool stacked;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // The correct fill arrives as a sweep over the plain surface; the border changes at once.
    final (bg, border, fg) = switch (state) {
      PickState.correct => (c.surface, c.correct, c.correct),
      PickState.wrong => (c.wrongSoft, c.wrong, c.wrong),
      PickState.pending => (c.surfaceRaised, c.textSecondary, c.textPrimary),
      PickState.selected => (c.saffron.withValues(alpha: 0.14), c.saffron, c.saffronText),
      PickState.none => (c.surface, c.outline, c.textPrimary),
    };
    final onPick = this.onPick;
    final url = imageUrl;
    final image = url == null
        ? null
        : ClipRRect(
            borderRadius: BorderRadius.circular(LammaRadius.sm),
            child: CachedNetworkImage(imageUrl: url, fit: BoxFit.cover, width: double.infinity),
          );
    final label = Padding(
      padding: EdgeInsets.only(top: imageUrl != null ? 6 : 0),
      child: Text(
        option.text ?? '',
        style: LammaType.titleMd.copyWith(color: fg),
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return ShakeOnce(
      trigger: state == PickState.wrong,
      child: Squishy(
        onTap: onPick == null ? null : () => onPick(FlyTo.centerOf(context) ?? Offset.zero),
        enabled: onPick != null,
        child: AnimatedContainer(
          duration: Motion.base,
          curve: Motion.emphasized,
          decoration: ShapeDecoration(
            color: bg,
            shape: LammaShape.squircle(
              LammaRadius.md,
              side: BorderSide(color: border, width: state == PickState.none ? 1 : 2),
            ),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: state == PickState.correct ? 1 : 0),
            duration: Motion.base,
            curve: Motion.emphasized,
            builder: (context, v, child) => SweepFill(
              progress: v,
              color: c.correctSoft,
              borderRadius: BorderRadius.circular(LammaRadius.md),
              child: child,
            ),
            // The mark sits in the corner so a verdict never re-lays the tile out.
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Padding(
                  padding: EdgeInsets.all(stacked ? 14 : 10),
                  // Stacked, the tile takes its content's height; in the grid, the cell's.
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: stacked ? MainAxisSize.min : MainAxisSize.max,
                    children: [
                      if (image != null)
                        if (stacked)
                          SizedBox(height: 120, child: image)
                        else
                          Expanded(child: image),
                      if (option.text != null)
                        if (stacked)
                          label
                        else
                          // Beside an image the label keeps its size; alone it may shrink.
                          Flexible(flex: imageUrl == null ? 1 : 0, child: label),
                    ],
                  ),
                ),
                if (state == PickState.correct || state == PickState.wrong)
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: Icon(
                      state == PickState.correct ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
                      color: state == PickState.correct ? c.correct : c.wrong,
                      size: LammaIconSize.md,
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

/// Swipe right = true, left = false, plus two buttons for accessibility.
///
/// The swipe is physical, so the hint and the buttons are laid out left to
/// right in every locale: false on the left, true on the right, as the host's
/// verdict switch does.
class TrueFalseInput extends StatefulWidget {
  const TrueFalseInput({
    required this.onPick,
    required this.picked,
    required this.pickState,
    super.key,
    this.onPickAt,
    this.canRepick = false,
  });

  final ValueChanged<bool> onPick;
  final bool? picked;
  final PickState pickState;

  /// The buttons and the swipe stay live after a pick, so the player can change it.
  final bool canRepick;

  /// Takes the pick instead of [onPick], with the card's global centre.
  final void Function(bool value, Offset origin)? onPickAt;

  @override
  State<TrueFalseInput> createState() => _TrueFalseInputState();
}

class _TrueFalseInputState extends State<TrueFalseInput> {
  static const double _markSize = 40;

  double _dx = 0;

  void _pick(bool value) {
    final at = widget.onPickAt;
    if (at == null) {
      widget.onPick(value);
    } else {
      at(value, FlyTo.centerOf(context) ?? Offset.zero);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final done = widget.picked != null;
    final locked = done && !widget.canRepick;
    final color = switch (widget.pickState) {
      PickState.correct => c.correct,
      PickState.wrong => c.wrong,
      PickState.selected => c.saffron,
      _ => c.textSecondary,
    };
    final yes = Icon(LammaIcons.checkCircle, size: _markSize, color: c.correct);
    final no = Icon(LammaIcons.cancelCircle, size: _markSize, color: c.wrong);
    // After the verdict the pick is named and takes the verdict's colour: a right "false"
    // is a green box, and a red ✗ inside it would read as wrong.
    final verdict = widget.pickState == PickState.correct || widget.pickState == PickState.wrong;
    Widget judged(bool value) => Directionality(
      textDirection: Directionality.of(context),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            value ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
            size: _markSize,
            color: color,
          ),
          const SizedBox(width: LammaSpace.sm),
          Text(
            value ? l10n.answerTrue : l10n.answerFalse,
            style: LammaType.titleLg.copyWith(color: color),
          ),
        ],
      ),
    );
    final ambient = Directionality.of(context);
    Widget button({required bool value}) => Expanded(
      child: Directionality(
        textDirection: ambient,
        child: LammaButton(
          label: value ? l10n.answerTrue : l10n.answerFalse,
          icon: value
              ? Icon(LammaIcons.checkCircle, color: c.correct)
              : Icon(LammaIcons.cancelCircle, color: c.wrong),
          kind: done && widget.picked == value && widget.canRepick
              ? LammaButtonKind.primary
              : LammaButtonKind.secondary,
          onPressed: locked ? null : () => _pick(value),
        ),
      ),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Column(
        children: [
          GestureDetector(
            onHorizontalDragUpdate: locked
                ? null
                : (d) => setState(() => _dx = (_dx + d.delta.dx).clamp(-140, 140)),
            onHorizontalDragEnd: locked
                ? null
                : (_) {
                    if (_dx.abs() > 80) _pick(_dx > 0);
                    setState(() => _dx = 0);
                  },
            child: AnimatedContainer(
              duration: _dx == 0 ? Motion.base : Duration.zero,
              curve: Motion.back,
              transform: Matrix4.translationValues(_dx, 0, 0)..rotateZ(_dx / 900),
              height: 120,
              decoration: ShapeDecoration(
                color: done ? color.withValues(alpha: 0.15) : c.surface,
                shape: LammaShape.squircle(
                  LammaRadius.lg,
                  side: BorderSide(color: done ? color : c.outlineStrong, width: 2),
                ),
              ),
              alignment: Alignment.center,
              child: switch (_dx > 30 ? true : (_dx < -30 ? false : widget.picked)) {
                true => verdict ? judged(true) : yes,
                false => verdict ? judged(false) : no,
                null => Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const LammaEmoji('👈', size: _markSize),
                    const SizedBox(width: LammaSpace.sm),
                    no,
                    const SizedBox(width: LammaSpace.xl),
                    yes,
                    const SizedBox(width: LammaSpace.sm),
                    const LammaEmoji('👉', size: _markSize),
                  ],
                ),
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [button(value: false), const SizedBox(width: 10), button(value: true)]),
        ],
      ),
    );
  }
}

class SliderInput extends StatefulWidget {
  const SliderInput({
    required this.range,
    required this.onSubmit,
    required this.answered,
    super.key,
    this.revealValue,
    this.closeness,
    this.onSubmitAt,
    this.onChanged,
  });

  final SliderRange range;
  final ValueChanged<double> onSubmit;

  /// Every move of the thumb before the confirm: the value a time-up takes.
  final ValueChanged<double>? onChanged;

  /// Takes the submit instead of [onSubmit], with the input's global centre.
  final void Function(double value, Offset origin)? onSubmitAt;
  final bool answered;
  final double? revealValue;
  final double? closeness;

  @override
  State<SliderInput> createState() => _SliderInputState();
}

class _SliderInputState extends State<SliderInput> {
  late double _value = (widget.range.min + widget.range.max) / 2;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final step = widget.range.step;
    final divisions = step == null || step <= 0
        ? null
        : ((widget.range.max - widget.range.min) / step).round().clamp(1, 1000);
    final label = step != null && step < 1 ? _value.toStringAsFixed(2) : _value.round().toString();
    return Column(
      children: [
        Text(
          '$label ${widget.range.unit ?? ''}',
          style: LammaType.numberScore.copyWith(
            fontSize: 40,
            color: widget.answered
                ? (widget.closeness == 1 ? c.correct : c.saffronText)
                : c.textPrimary,
          ),
          textDirection: TextDirection.ltr,
        ),
        Slider(
          value: _value,
          min: widget.range.min,
          max: widget.range.max,
          divisions: divisions,
          activeColor: c.saffron,
          onChanged: widget.answered
              ? null
              : (v) {
                  setState(() => _value = v);
                  widget.onChanged?.call(v);
                },
        ),
        Row(
          children: [
            Text(
              '${widget.range.min}',
              style: LammaType.labelMd.copyWith(color: c.textMuted),
              textDirection: TextDirection.ltr,
            ),
            const Spacer(),
            Text(
              '${widget.range.max}',
              style: LammaType.labelMd.copyWith(color: c.textMuted),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
        if (widget.answered && widget.revealValue != null)
          EmojiText(
            '🎯 ${widget.revealValue}',
            style: LammaType.titleMd.copyWith(color: c.correct),
            textDirection: TextDirection.ltr,
          ),
        if (!widget.answered) ...[
          const SizedBox(height: 10),
          LammaButton(
            label: context.l10n.confirmAnswer,
            icon: const Icon(LammaIcons.check),
            expand: false,
            size: LammaButtonSize.md,
            onPressed: () {
              final at = widget.onSubmitAt;
              if (at == null) {
                widget.onSubmit(_value);
              } else {
                at(_value, FlyTo.centerOf(context) ?? Offset.zero);
              }
            },
          ),
        ],
      ],
    );
  }
}

class EmojiInput extends StatelessWidget {
  const EmojiInput({
    required this.options,
    required this.onPick,
    required this.picked,
    required this.pickState,
    super.key,
    this.onPickAt,
    this.canRepick = false,
  });

  final List<String> options;
  final ValueChanged<String> onPick;
  final String? picked;
  final PickState pickState;

  /// The tiles stay tappable after a pick, so the player can change it.
  final bool canRepick;

  /// Takes the pick instead of [onPick], with the tile's global centre.
  final void Function(String emoji, Offset origin)? onPickAt;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      alignment: WrapAlignment.center,
      children: [
        for (final (i, e) in options.indexed)
          StaggerIn(
            index: i,
            child: Builder(
              builder: (tile) => Squishy(
                onTap: picked == null || canRepick
                    ? () => onPickAt == null
                          ? onPick(e)
                          : onPickAt!(e, FlyTo.centerOf(tile) ?? Offset.zero)
                    : null,
                child: AnimatedContainer(
                  duration: Motion.base,
                  width: 64,
                  height: 64,
                  decoration: ShapeDecoration(
                    color: picked == e
                        ? switch (pickState) {
                            PickState.correct => c.correctSoft,
                            PickState.wrong => c.wrongSoft,
                            PickState.selected => c.saffron.withValues(alpha: 0.14),
                            _ => c.surfaceRaised,
                          }
                        : c.surface,
                    shape: LammaShape.squircle(
                      LammaRadius.md,
                      side: BorderSide(
                        color: picked == e
                            ? switch (pickState) {
                                PickState.correct => c.correct,
                                PickState.selected => c.saffron,
                                _ => c.wrong,
                              }
                            : c.outline,
                        width: picked == e && pickState == PickState.selected ? 2 : 1,
                      ),
                    ),
                  ),
                  alignment: Alignment.center,
                  child: LammaEmoji(e, size: 36),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Shows the answer state of a free-text row (CLASSIC rows, PICTURE_BOX).
class AnswerSlot extends StatelessWidget {
  const AnswerSlot({required this.text, required this.state, super.key, this.compact = false});

  final String? text;
  final PickState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final filled = text != null && text!.isNotEmpty;
    final (bg, border, fg) = switch (state) {
      PickState.correct => (c.correctSoft, c.correct, c.correct),
      PickState.wrong => (c.wrongSoft, c.wrong, c.wrong),
      _ => (Colors.transparent, c.outlineStrong, c.textMuted),
    };
    return AnimatedContainer(
      duration: Motion.base,
      curve: Motion.emphasized,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? LammaSpace.sm : LammaSpace.md,
        vertical: compact ? LammaSpace.xs : LammaSpace.sm,
      ),
      decoration: ShapeDecoration(
        color: bg,
        shape: StadiumBorder(
          side: BorderSide(
            color: border,
            width: filled ? 1.5 : 1,
            style: filled ? BorderStyle.solid : BorderStyle.solid,
          ),
        ),
      ),
      child: Text(
        filled ? text! : '· · ·',
        style: (compact ? LammaType.labelLg : LammaType.titleMd).copyWith(color: fg),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

/// Shared "coming soon" chip for inputs not shipped yet (handwriting, voice, pin on map).
class InputComingSoon extends StatelessWidget {
  const InputComingSoon({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: EmojiText(
        '$label · ${context.l10n.comingSoon}',
        style: LammaType.labelLg.copyWith(color: c.textMuted),
      ),
    );
  }
}
