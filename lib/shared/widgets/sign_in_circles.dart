import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';
import '../motion/motion.dart';

enum SignInMethod { google, apple, email }

/// The other ways in, side by side as round buttons under an "or continue with" rule.
/// A method with no callback is left out; [busy] spins that method's button and
/// [enabled] false holds them all while another way in is running.
class SignInCircles extends StatelessWidget {
  const SignInCircles({
    super.key,
    this.onGoogle,
    this.onApple,
    this.onEmail,
    this.busy,
    this.enabled = true,
  });

  final VoidCallback? onGoogle;
  final VoidCallback? onApple;
  final VoidCallback? onEmail;
  final SignInMethod? busy;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final methods = [
      if (onGoogle != null) (SignInMethod.google, onGoogle!),
      if (onApple != null) (SignInMethod.apple, onApple!),
      if (onEmail != null) (SignInMethod.email, onEmail!),
    ];
    if (methods.isEmpty) return const SizedBox.shrink();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const OrDivider(),
        const SizedBox(height: LammaSpace.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, (method, onTap)) in methods.indexed) ...[
              if (i > 0) const SizedBox(width: LammaSpace.xl),
              SignInCircle(
                method: method,
                loading: busy == method,
                onPressed: enabled && busy == null ? onTap : null,
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// A hairline either side of "or continue with".
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final line = Expanded(child: Container(height: 1, color: c.hairline));
    return Row(
      children: [
        line,
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
          child: Text(
            context.l10n.orContinueWith,
            style: LammaType.labelMd.copyWith(color: c.textMuted),
          ),
        ),
        line,
      ],
    );
  }
}

/// One way in as a round button. Google keeps its G on white (near-black in dark) and
/// Apple its logo on black (white in dark), as each brand allows for a logo-only button;
/// the two are the same size so neither reads as the lesser option. Named in a tooltip
/// and to screen readers.
class SignInCircle extends StatelessWidget {
  const SignInCircle({required this.method, super.key, this.onPressed, this.loading = false});

  final SignInMethod method;
  final VoidCallback? onPressed;
  final bool loading;

  static const double size = 56;

  /// Room under every face for the lip, so a flat Apple button lines up with the others.
  static const double _lipRoom = 4;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onPressed != null && !loading;
    final (face, lip, fg, border) = switch (method) {
      SignInMethod.google =>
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
      SignInMethod.apple =>
        dark
            ? (AppleBrand.white, Colors.transparent, AppleBrand.black, null)
            : (AppleBrand.black, Colors.transparent, AppleBrand.white, null),
      SignInMethod.email => (
        c.surfaceRaised,
        dark ? c.surface : Color.alphaBlend(c.outlineStrong, c.surfaceRaised),
        c.saffronText,
        c.outlineStrong,
      ),
    };
    final lipHeight = method == SignInMethod.apple ? 0.0 : _lipRoom;
    final label = switch (method) {
      SignInMethod.google => l10n.signInWithGoogle,
      SignInMethod.apple => l10n.signInWithApple,
      SignInMethod.email => l10n.signInWithEmail,
    };
    final Widget mark = switch (method) {
      SignInMethod.google => Image.asset(
        'assets/images/google_g.png',
        width: 24,
        height: 24,
        excludeFromSemantics: true,
      ),
      SignInMethod.apple => Icon(LammaIcons.apple, size: 26, color: fg),
      SignInMethod.email => Icon(LammaIcons.mail, size: LammaIconSize.md, color: fg),
    };
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Opacity(
        opacity: enabled || loading ? 1 : 0.5,
        child: Squishy(
          enabled: enabled,
          onTap: onPressed,
          semanticLabel: label,
          pressedScale: 0.94,
          pressedBuilder: (context, pressed, child) {
            final drop = lipHeight * pressed;
            return SizedBox(
              width: size,
              height: size + _lipRoom,
              child: Stack(
                children: [
                  Positioned(
                    left: 0,
                    right: 0,
                    top: lipHeight,
                    height: size,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(color: lip, shape: const CircleBorder()),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: drop,
                    height: size,
                    child: DecoratedBox(
                      decoration: ShapeDecoration(
                        color: face,
                        shape: CircleBorder(
                          side: border == null
                              ? BorderSide.none
                              : BorderSide(color: border, width: 1.5),
                        ),
                      ),
                      child: child,
                    ),
                  ),
                ],
              ),
            );
          },
          child: Center(
            child: loading
                ? SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
                  )
                : mark,
          ),
        ),
      ),
    );
  }
}
