import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

enum LammaButtonKind { primary, secondary, ghost, danger }

/// The squishy 3D button: a darker lip under the face collapses on press.
class LammaButton extends StatelessWidget {
  const LammaButton({
    required this.label,
    super.key,
    this.onPressed,
    this.kind = LammaButtonKind.primary,
    this.icon,
    this.trailing,
    this.loading = false,
    this.expand = true,
    this.size = LammaButtonSize.lg,
  });

  final String label;
  final VoidCallback? onPressed;
  final LammaButtonKind kind;
  final Widget? icon;
  final Widget? trailing;
  final bool loading;
  final bool expand;
  final LammaButtonSize size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onPressed != null && !loading;
    final (face, lip, fg, border) = switch (kind) {
      LammaButtonKind.primary => (c.saffron, c.saffronDeep, c.onSaffron, null),
      LammaButtonKind.secondary => (c.surfaceRaised, c.surface, c.textPrimary, c.outlineStrong),
      LammaButtonKind.ghost => (Colors.transparent, Colors.transparent, c.saffronText, c.outline),
      LammaButtonKind.danger => (
        c.wrongSoft,
        Colors.transparent,
        c.wrong,
        c.wrong.withValues(alpha: 0.5),
      ),
    };
    final lipHeight = kind == LammaButtonKind.primary || kind == LammaButtonKind.secondary
        ? 4.0
        : 0.0;
    final height = size.height;
    final textStyle = (size == LammaButtonSize.lg ? LammaType.displaySm : LammaType.titleMd)
        .copyWith(color: fg);
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (loading)
          SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
          )
        else ...[
          if (icon != null) ...[
            IconTheme(
              data: IconThemeData(color: fg, size: 22),
              child: icon!,
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Text(label, style: textStyle, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            IconTheme(
              data: IconThemeData(color: fg, size: 22),
              child: trailing!,
            ),
          ],
        ],
      ],
    );
    return Opacity(
      opacity: enabled || loading ? 1 : 0.5,
      child: Squishy(
        enabled: enabled,
        onTap: onPressed,
        semanticLabel: label,
        pressedScale: 0.98,
        pressedBuilder: (context, pressed, child) {
          final drop = lipHeight * pressed;
          return SizedBox(
            height: height + lipHeight,
            child: Stack(
              children: [
                Positioned(
                  left: 0,
                  right: 0,
                  top: lipHeight,
                  height: height,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(color: lip, shape: LammaShape.button()),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: drop,
                  height: height,
                  child: DecoratedBox(
                    decoration: ShapeDecoration(
                      color: face,
                      shape: LammaShape.button(
                        side: border == null
                            ? BorderSide.none
                            : BorderSide(color: border, width: 1.5),
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: size == LammaButtonSize.lg ? 20 : 14,
                      ),
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
        child: Center(child: content),
      ),
    );
  }
}

enum LammaButtonSize {
  md(44),
  lg(54);

  const LammaButtonSize(this.height);

  final double height;
}
