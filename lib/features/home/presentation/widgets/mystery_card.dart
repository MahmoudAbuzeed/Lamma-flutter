import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/errors/error_presenter.dart';
import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/quiz_card_tile.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../quiz/domain/quiz_card.dart';
import '../../../quiz/presentation/format_label.dart';
import '../../data/mystery_card_controller.dart';

/// Home's lucky card: face-down until tapped, then it turns over to a random quiz with a
/// Play button; shuffle turns it back and draws again.
class MysteryCard extends ConsumerWidget {
  const MysteryCard({super.key});

  static const double _pad = 14;
  static const double _art = 96;

  static double _line(TextScaler scaler, TextStyle style) =>
      scaler.scale(style.fontSize!) * style.height!;

  /// Tall enough for the revealed face at the current text scale: label, two title lines,
  /// a stats line and the button row.
  static double height(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final text =
        _line(scaler, LammaType.labelSm) +
        2 * _line(scaler, LammaType.titleMd) +
        _line(scaler, LammaType.labelSm) +
        8 +
        LammaButtonSize.md.height;
    return 2 * _pad + 2 + math.max(_art, text);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final state = ref.watch(mysteryCardControllerProvider);
    final card = state.hasError ? null : state.value;
    ref.listen(mysteryCardControllerProvider, (prev, next) {
      if (prev?.isLoading != true || next.isLoading) return;
      if (next.hasError) {
        showError(context, next.error!);
        return;
      }
      final drawn = next.value;
      if (drawn == null) {
        showToast(context, l10n.luckyCardEmpty);
        return;
      }
      unawaited(ref.read(sfxServiceProvider).play(Sfx.reveal, volume: 0.7));
      ref.read(hapticsProvider).light();
      ref
          .read(analyticsProvider)
          .track('mystery_card_flip', props: {'quiz': drawn.id, 'format': drawn.format.wire});
    });
    final controller = ref.read(mysteryCardControllerProvider.notifier);
    return SizedBox(
      height: height(context),
      child: FlipCard(
        flipped: card != null,
        // Turning back only happens on shuffle, so landing face-down means "draw again".
        onFlipped: (back) {
          if (!back) unawaited(controller.draw());
        },
        // The slot is sized for the taller revealed face; face down fills it rather than
        // floating in the middle with a gap above and below.
        front: SizedBox.expand(
          child: _FaceDown(loading: state.isLoading, onTap: controller.draw),
        ),
        back: card == null
            ? const SizedBox.shrink()
            : _Revealed(
                card: card,
                onPlay: () {
                  ref.read(analyticsProvider).track('mystery_card_play', props: {'quiz': card.id});
                  context.push(Routes.quiz(card.id));
                },
                onShuffle: controller.reset,
              ),
      ),
    );
  }
}

class _FaceDown extends StatelessWidget {
  const _FaceDown({required this.loading, required this.onTap});

  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(PaneHue.amethyst);
    final l10n = context.l10n;
    return _Wobble(
      active: loading,
      child: GlassPane(
        hue: PaneHue.amethyst,
        padding: const EdgeInsets.all(MysteryCard._pad),
        glowAt: AlignmentDirectional.centerStart,
        onTap: loading ? null : onTap,
        // Laid out as the revealed face is: the mark where the cover will be, the name where
        // the quiz's will be and the way in where Play will be, so the card that turns over
        // is the one that was lying there, and the slot (sized for that face) is used.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: MysteryCard._art,
                height: MysteryCard._art,
                decoration: ShapeDecoration(
                  color: pane.onFaint,
                  shape: LammaShape.squircle(LammaRadius.md),
                ),
                alignment: Alignment.center,
                child: Text(
                  '?',
                  style: LammaType.displayLg.copyWith(color: pane.on),
                  textDirection: TextDirection.ltr,
                ),
              ),
            ),
            const SizedBox(width: MysteryCard._pad),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.luckyCard,
                    style: LammaType.titleLg.copyWith(color: pane.on),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Text(
                        l10n.luckyCardHint,
                        style: LammaType.labelMd.copyWith(color: pane.onMuted),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  LammaButton(
                    label: l10n.luckyCardDraw,
                    kind: LammaButtonKind.secondary,
                    size: LammaButtonSize.md,
                    icon: const Icon(LammaIcons.dice),
                    loading: loading,
                    onPressed: onTap,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Revealed extends StatelessWidget {
  const _Revealed({required this.card, required this.onPlay, required this.onShuffle});

  final QuizCard card;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      padding: const EdgeInsets.all(MysteryCard._pad),
      onTap: onPlay,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.topCenter,
            child: SizedBox(
              width: MysteryCard._art,
              height: MysteryCard._art,
              child: QuizCover(card: card, radius: LammaRadius.md),
            ),
          ),
          const SizedBox(width: MysteryCard._pad),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.luckyPick, style: LammaType.labelSm.copyWith(color: c.saffronText)),
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    card.title,
                    textDirection: AppLocale.directionFor(card.lang),
                    style: LammaType.titleMd.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${card.format.emoji} ${card.questionsLabel(l10n)} · ${l10n.minutesShort(card.minutes)}',
                  style: LammaType.labelSm.copyWith(color: c.textMuted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const Spacer(),
                Row(
                  children: [
                    Expanded(
                      child: LammaButton(
                        label: l10n.playCta,
                        icon: const Icon(LammaIcons.play),
                        size: LammaButtonSize.md,
                        onPressed: onPlay,
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    Tooltip(
                      message: l10n.shuffle,
                      child: Squishy(
                        onTap: onShuffle,
                        child: Container(
                          width: LammaButtonSize.md.height,
                          height: LammaButtonSize.md.height,
                          decoration: ShapeDecoration(
                            color: c.surfaceRaised,
                            shape: LammaShape.squircle(
                              LammaRadius.md,
                              side: BorderSide(color: c.outlineStrong),
                            ),
                          ),
                          child: Icon(LammaIcons.shuffle, color: c.textPrimary),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A gentle rock while the draw is in flight; one controller, running only then.
class _Wobble extends StatefulWidget {
  const _Wobble({required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<_Wobble> createState() => _WobbleState();
}

class _WobbleState extends State<_Wobble> with SingleTickerProviderStateMixin {
  AnimationController? _ctrl;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_Wobble oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final on = widget.active && context.motion.decor;
    if (on) {
      _ctrl ??= AnimationController(vsync: this, duration: const Duration(milliseconds: 600));
      if (!_ctrl!.isAnimating) _ctrl!.repeat(reverse: true);
    } else {
      _ctrl?.stop();
      _ctrl?.value = 0.5;
    }
  }

  @override
  void dispose() {
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _ctrl;
    if (ctrl == null) return widget.child;
    return AnimatedBuilder(
      animation: ctrl,
      builder: (context, child) => Transform.rotate(
        angle: (Curves.easeInOut.transform(ctrl.value) - 0.5) * 2 * 1.5 * math.pi / 180,
        child: child,
      ),
      child: widget.child,
    );
  }
}
