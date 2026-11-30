import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/mode.dart';
import '../domain/quiz_detail.dart';
import 'mode_style.dart';

/// A play mode as a card: the front sells it (emblem, name, hook, Nour), the back
/// lists its rules and plays it. With [onSelect] the front tap selects and a long-press or the
/// corner button turns it; without, the front tap turns it.
class ModeCard extends StatefulWidget {
  const ModeCard({
    required this.mode,
    super.key,
    this.selected = false,
    this.onSelect,
    this.onPlay,
    this.onFlipped,
    this.playing = false,
    this.best,
    this.width = railWidth,
  });

  final Mode mode;
  final bool selected;
  final VoidCallback? onSelect;
  final VoidCallback? onPlay;
  final ValueChanged<bool>? onFlipped;
  final bool playing;
  final MyBest? best;
  final double width;

  static const double railWidth = 150;
  static const double _pad = 12;
  static const double _peek = 36;

  static double _line(TextScaler scaler, TextStyle style) =>
      scaler.scale(style.fontSize!) * style.height!;

  /// Large text fits fewer words on a line of this narrow card, so the hook gets a third.
  static int _hookLines(TextScaler scaler) => scaler.scale(10) > 12 ? 3 : 2;

  /// Height of a card for the current text scale: emblem row, a one-line name, a two-line
  /// hook and the band Nour peeks out of. Every card in a rail shares it.
  static double railHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return 2 * _pad +
        2 + // border
        32 + // emblem row
        4 +
        _line(scaler, LammaType.titleLg) +
        2 +
        _hookLines(scaler) * _line(scaler, LammaType.labelSm) +
        _peek;
  }

  @override
  State<ModeCard> createState() => _ModeCardState();
}

class _ModeCardState extends State<ModeCard> {
  bool _flipped = false;

  void _toggle() {
    setState(() => _flipped = !_flipped);
    widget.onFlipped?.call(_flipped);
  }

  @override
  Widget build(BuildContext context) {
    final style = modeStyleOf(context, widget.mode);
    return SizedBox(
      width: widget.width,
      height: ModeCard.railHeight(context),
      child: FlipCard(
        flipped: _flipped,
        front: _Front(
          mode: widget.mode,
          style: style,
          selected: widget.selected,
          onTap: widget.onSelect ?? _toggle,
          onFlip: _toggle,
        ),
        back: _Back(
          mode: widget.mode,
          style: style,
          selected: widget.selected,
          best: widget.best,
          playing: widget.playing,
          playLabel: context.l10n.playCta,
          onPlay: widget.onPlay,
          onFlip: _toggle,
        ),
      ),
    );
  }
}

class _Front extends StatelessWidget {
  const _Front({
    required this.mode,
    required this.style,
    required this.selected,
    required this.onTap,
    required this.onFlip,
  });

  final Mode mode;
  final ModeStyle style;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return Squishy(
      onTap: onTap,
      onLongPress: onFlip,
      pressedScale: 0.97,
      child: GlowCard(
        padding: EdgeInsets.zero,
        glow: selected ? GlowLevel.soft : GlowLevel.paper,
        accent: style.accent,
        borderSide: selected ? BorderSide(color: style.accent, width: 2) : null,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: LammaShape.squircle(LammaRadius.lg)),
          child: Stack(
            children: [
              Padding(
                padding: const EdgeInsets.all(ModeCard._pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 32,
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: ShapeDecoration(
                              color: Color.alphaBlend(
                                style.accent.withValues(alpha: 0.14),
                                c.surface,
                              ),
                              shape: LammaShape.squircle(LammaRadius.xs),
                            ),
                            child: LammaEmoji(style.emblem, size: 22),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            PopIn(
                              child: Icon(
                                LammaIcons.checkCircle,
                                size: LammaIconSize.md,
                                color: c.saffron,
                              ),
                            ),
                          ],
                          const Spacer(),
                          FlipButton(
                            tooltip: l10n.flipForDetails,
                            icon: LammaIcons.info,
                            onTap: onFlip,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mode.name,
                      style: LammaType.titleLg.copyWith(color: c.textPrimary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      style.hook,
                      style: LammaType.labelSm.copyWith(color: c.textSecondary),
                      maxLines: ModeCard._hookLines(MediaQuery.textScalerOf(context)),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const PositionedDirectional(
                end: -6,
                bottom: -16,
                child: Mascot(size: 44, animate: false),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Back extends StatelessWidget {
  const _Back({
    required this.mode,
    required this.style,
    required this.selected,
    required this.best,
    required this.playing,
    required this.playLabel,
    required this.onPlay,
    required this.onFlip,
  });

  final Mode mode;
  final ModeStyle style;
  final bool selected;
  final MyBest? best;
  final bool playing;
  final String playLabel;
  final VoidCallback? onPlay;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final roomy = MediaQuery.textScalerOf(context).scale(10) <= 11.5;
    return GlowCard(
      padding: const EdgeInsets.all(ModeCard._pad),
      accent: style.accent,
      borderSide: selected ? BorderSide(color: style.accent, width: 2) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  mode.name,
                  style: LammaType.labelLg.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              FlipButton(tooltip: l10n.flipBack, onTap: onFlip),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ClipRect(
              child: Align(
                alignment: AlignmentDirectional.topStart,
                child: Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [for (final t in mode.ruleTags()) RuleChip(t)],
                ),
              ),
            ),
          ),
          if (best != null)
            Row(
              children: [
                const LammaEmoji('🏅', size: LammaIconSize.xs),
                const SizedBox(width: LammaSpace.xs),
                Expanded(
                  child: Text(
                    l10n.yourBest,
                    style: LammaType.labelSm.copyWith(color: c.saffronText),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${best!.bestScore}',
                  textDirection: TextDirection.ltr,
                  style: LammaType.statSm.copyWith(color: c.saffronText),
                ),
              ],
            ),
          if (roomy)
            Row(
              children: [
                Icon(LammaIcons.playCircle, size: LammaIconSize.xs, color: c.textMuted),
                const SizedBox(width: LammaSpace.xs),
                Expanded(
                  child: Text(
                    l10n.plays(mode.plays),
                    style: LammaType.labelSm.copyWith(color: c.textMuted),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 6),
          // No icon: the card is 150 pt wide and the label must stay whole.
          LammaButton(
            label: playLabel,
            size: LammaButtonSize.md,
            loading: playing,
            onPressed: onPlay,
          ),
        ],
      ),
    );
  }
}
