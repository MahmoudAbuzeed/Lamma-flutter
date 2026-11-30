import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// [accent] is the amber button for a primary action that sits on a glass pane, where the
/// teal [primary] would vanish. [google] is only for `GoogleSignInButton`, [apple] only for
/// `AppleSignInButton`: each brand's rules set their colours.
enum LammaButtonKind { primary, accent, secondary, ghost, danger, google, apple }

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

  /// The width a button needs to show [label] whole, for choosing a layout before building.
  static double widthFor(
    BuildContext context,
    String label, {
    bool withIcon = false,
    LammaButtonSize size = LammaButtonSize.lg,
  }) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: _textStyle(size)),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width + 2 * _padding(size) + (withIcon ? _iconSize + _iconGap : 0);
  }

  static const double _iconSize = 22;
  static const double _iconGap = 10;

  static double _padding(LammaButtonSize size) => size == LammaButtonSize.lg ? 20 : 14;

  static TextStyle _textStyle(LammaButtonSize size) =>
      size == LammaButtonSize.lg ? LammaType.displaySm : LammaType.titleMd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final enabled = onPressed != null && !loading;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final boost = context.feel.radiusBoost;
    final (face, lip, fg, border) = switch (kind) {
      LammaButtonKind.primary => (c.saffron, c.saffronDeep, c.onSaffron, null),
      LammaButtonKind.accent => (c.coin, c.coinShade, LammaPanes.ink, null),
      LammaButtonKind.secondary => (
        c.surfaceRaised,
        // The lip must read darker than the face: surface does in dark but is white in light.
        dark ? c.surface : Color.alphaBlend(c.outlineStrong, c.surfaceRaised),
        c.textPrimary,
        c.outlineStrong,
      ),
      LammaButtonKind.ghost => (Colors.transparent, Colors.transparent, c.saffronText, c.outline),
      LammaButtonKind.danger => (
        c.wrongSoft,
        Colors.transparent,
        c.wrong,
        c.wrong.withValues(alpha: 0.5),
      ),
      LammaButtonKind.google =>
        dark
            ? (
                GoogleBrand.darkFace,
                // The stroke's grey would read as a lit edge under a near-black face.
                Color.lerp(GoogleBrand.darkFace, Colors.black, 0.7)!,
                GoogleBrand.darkText,
                GoogleBrand.darkStroke,
              )
            : (
                GoogleBrand.lightFace,
                GoogleBrand.lightStroke,
                GoogleBrand.lightText,
                GoogleBrand.lightStroke,
              ),
      // Apple's button is flat: no lip, no tint.
      LammaButtonKind.apple =>
        dark
            ? (AppleBrand.white, Colors.transparent, AppleBrand.black, null)
            : (AppleBrand.black, Colors.transparent, AppleBrand.white, null),
    };
    final lipHeight = switch (kind) {
      LammaButtonKind.primary ||
      LammaButtonKind.accent ||
      LammaButtonKind.secondary ||
      LammaButtonKind.google => 4.0,
      _ => 0.0,
    };
    final height = size.height;
    final textStyle = _textStyle(size).copyWith(color: fg);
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
              data: IconThemeData(color: fg, size: _iconSize),
              child: icon!,
            ),
            const SizedBox(width: _iconGap),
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
          // The face is the Stack's only unpositioned child, so it decides the
          // width: the parent's in a stretched slot, the label's in a Row.
          return Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: lipHeight,
                height: height,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: lip,
                    shape: LammaShape.button(boost: boost),
                  ),
                ),
              ),
              Padding(
                padding: EdgeInsets.only(top: drop, bottom: lipHeight - drop),
                child: SizedBox(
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
                      padding: EdgeInsets.symmetric(horizontal: _padding(size)),
                      child: child,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
        child: Center(widthFactor: expand ? null : 1, child: content),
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
