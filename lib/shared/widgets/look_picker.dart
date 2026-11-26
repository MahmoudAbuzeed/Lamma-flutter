import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import '../motion/motion.dart';
import 'glass_pane.dart';
import 'mascot.dart';

/// The primary colour of [look] in the current brightness, as a small round swatch.
class LookDot extends StatelessWidget {
  const LookDot({required this.look, super.key, this.size = 14});

  final LammaLook look;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = LammaColors.of(look, Theme.of(context).brightness);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [c.saffron, c.lilac]),
        // Keeps the dot readable on a selected segment filled with the same pink.
        border: Border.all(color: c.surface, width: 1.5),
      ),
    );
  }
}

/// One look drawn in its own theme, so the player sees what they are picking: its brand pane
/// with Nour, its name and a line about it. Two of these side by side are the intro's style
/// choice, a choice between equals.
class LookChoiceCard extends StatelessWidget {
  const LookChoiceCard({
    required this.look,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final LammaLook look;
  final bool selected;
  final VoidCallback onTap;

  static final Map<(LammaLook, Brightness), ThemeData> _themes = {};

  static ThemeData _theme(LammaLook look, Brightness brightness) =>
      _themes[(look, brightness)] ??= buildLammaTheme(brightness, look);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final (name, hint) = switch (look) {
      LammaLook.classic => (l10n.lookClassic, l10n.lookClassicHint),
      LammaLook.blossom => (l10n.lookBlossom, l10n.lookBlossomHint),
    };
    return Theme(
      data: _theme(look, Theme.of(context).brightness),
      child: Builder(
        builder: (context) {
          final c = context.colors;
          return Semantics(
            selected: selected,
            button: true,
            label: name,
            excludeSemantics: true,
            child: AnimatedContainer(
              duration: Motion.base,
              curve: Motion.emphasized,
              padding: const EdgeInsets.all(3),
              decoration: ShapeDecoration(
                shape: LammaShape.squircle(
                  LammaRadius.xl + context.feel.radiusBoost + 3,
                  side: BorderSide(color: selected ? c.saffron : Colors.transparent, width: 3),
                ),
              ),
              child: GlassPane(
                hue: PaneHue.teal,
                radius: LammaRadius.xl,
                hero: selected,
                onTap: onTap,
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.md,
                  LammaSpace.lg,
                  LammaSpace.md,
                  LammaSpace.lg,
                ),
                glowAt: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Mascot(
                      size: 84,
                      mood: selected ? MascotMood.happy : MascotMood.idle,
                      animate: selected,
                    ),
                    const SizedBox(height: LammaSpace.md),
                    Text(
                      name,
                      style: LammaType.displaySm,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: LammaSpace.xs),
                    Text(
                      hint,
                      style: LammaType.labelMd.copyWith(color: context.pane(PaneHue.teal).onMuted),
                      textAlign: TextAlign.center,
                      maxLines: 2,
                    ),
                    const SizedBox(height: LammaSpace.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final swatch in [c.saffron, c.lilac, c.coin])
                          Container(
                            width: 14,
                            height: 14,
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: swatch,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: context.pane(PaneHue.teal).on.withValues(alpha: 0.7),
                                width: 1.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
