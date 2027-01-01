import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// The photo of a place over the globe. It fills its box, so its edges may be cut; a tap
/// opens the whole of it, to zoom into.
class PlacePhoto extends StatelessWidget {
  const PlacePhoto({
    required this.url,
    required this.height,
    super.key,
    this.credit,
    this.number,
    this.total,
    this.margin = const EdgeInsets.fromLTRB(LammaSpace.gutter, LammaSpace.xs, LammaSpace.gutter, 0),
  });

  final EdgeInsetsGeometry margin;
  final String? url;
  final double height;
  final String? credit;

  /// This photo's place in the round, in its corner; nothing without them.
  final int? number;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final link = url;
    return AnimatedContainer(
      duration: context.motion.structure ? Motion.enter : Duration.zero,
      curve: Motion.emphasized,
      height: height,
      margin: margin,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        color: c.surfaceRaised,
        shape: LammaShape.squircle(LammaRadius.lg + context.feel.radiusBoost),
      ),
      child: link == null
          ? const Center(child: LammaEmoji('🖼️', size: 40))
          : WithMediaCredit(
              credit: credit,
              fill: true,
              child: Semantics(
                button: true,
                label: context.l10n.enlargePicture,
                child: GestureDetector(
                  onTap: () => showPlacePhoto(context, url: link, credit: credit),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      NetPicture(link, width: double.infinity, height: double.infinity),
                      if (number != null && total != null)
                        PositionedDirectional(
                          top: LammaSpace.sm,
                          start: LammaSpace.sm,
                          child: _Chip(text: '$number/$total'),
                        ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface.withValues(alpha: 0.85),
        shape: const StadiumBorder(),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm + 2, vertical: 4),
        child: Text(
          text,
          style: LammaType.statSm.copyWith(color: c.textPrimary),
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
}

/// The whole photo over the screen, to pinch into. A tap outside it, the close button or the
/// back gesture closes it; the question's clock keeps running.
Future<void> showPlacePhoto(BuildContext context, {required String url, String? credit}) {
  final c = context.colors;
  return showDialog<void>(
    context: context,
    barrierColor: c.canvas.withValues(alpha: 0.94),
    builder: (ctx) => SafeArea(
      child: Stack(
        fit: StackFit.expand,
        children: [
          WithMediaCredit(
            credit: credit,
            fill: true,
            child: InteractiveViewer(
              minScale: 1,
              maxScale: 5,
              child: NetPicture(
                url,
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
          ),
          PositionedDirectional(
            top: LammaSpace.sm,
            end: LammaSpace.sm,
            child: IconButton.filledTonal(
              tooltip: MaterialLocalizations.of(ctx).closeButtonTooltip,
              icon: const Icon(LammaIcons.close),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ),
        ],
      ),
    ),
  );
}
