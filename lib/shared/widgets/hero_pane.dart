import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glass_pane.dart';
import 'mascot.dart';

/// The lit pane a side of Home opens with: a title, what it holds under it, and Nour at the
/// end edge. Every state of a hero is drawn in this one frame, so it keeps its size when its
/// content changes or the card turns over.
class HeroPane extends StatelessWidget {
  const HeroPane({
    required this.hue,
    required this.mood,
    required this.title,
    required this.children,
    super.key,
    this.header,
    this.titleDirection,
    this.onTap,
  });

  final PaneHue hue;
  final MascotMood mood;

  /// A line above the title, across the pane's whole width.
  final Widget? header;
  final String title;

  /// The title's own direction, when it is content in another language.
  final TextDirection? titleDirection;

  /// Under the title, kept clear of Nour.
  final List<Widget> children;
  final VoidCallback? onTap;

  /// Room kept clear at the end edge for Nour.
  static const double mascotLane = 104;
  static const double minHeight = 188;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(hue);
    return GlassPane(
      hue: hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: EdgeInsets.zero,
      glowAt: const AlignmentDirectional(0.74, 0.2),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: minHeight),
        child: Stack(
          children: [
            PositionedDirectional(
              end: LammaSpace.sm,
              bottom: LammaSpace.xs,
              child: Mascot(size: 92, mood: mood),
            ),
            Padding(
              padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (header != null) ...[header!, const SizedBox(height: LammaSpace.sm)],
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: mascotLane),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            title,
                            textDirection: titleDirection,
                            style: LammaType.displayMd.copyWith(color: pane.on),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: LammaSpace.sm),
                        ...children,
                      ],
                    ),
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
