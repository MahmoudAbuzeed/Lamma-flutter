import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/mode.dart';
import 'mode_style.dart';

/// A play mode as a card: emblem, name, one line about it and Nour. A tap picks it, and
/// `ModeExplainer` then says how it is played.
class ModeCard extends StatelessWidget {
  const ModeCard({
    required this.mode,
    super.key,
    this.selected = false,
    this.onSelect,
    this.width = railWidth,
  });

  final Mode mode;
  final bool selected;
  final VoidCallback? onSelect;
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
  Widget build(BuildContext context) {
    final c = context.colors;
    final style = modeStyleOf(context, mode);
    return Semantics(
      button: onSelect != null,
      selected: selected,
      child: SizedBox(
        width: width,
        height: railHeight(context),
        child: Squishy(
          onTap: onSelect,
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
                    padding: const EdgeInsets.all(_pad),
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
                          maxLines: _hookLines(MediaQuery.textScalerOf(context)),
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
        ),
      ),
    );
  }
}
