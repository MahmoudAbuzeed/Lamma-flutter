import 'package:flutter/material.dart';

import 'lamma_colors.dart';

/// Elevation presets: colored glow in the dark theme, warm shadow in light.
/// At most one [hero] per screen; never animate a glow on a play screen.
abstract final class LammaGlow {
  static List<BoxShadow> none() => const [];

  static List<BoxShadow> soft(BuildContext context, {Color? accent}) {
    final c = context.colors;
    if (_isDark(context)) {
      return [BoxShadow(color: (accent ?? c.saffron).withValues(alpha: 0.2), blurRadius: 16)];
    }
    return [
      BoxShadow(
        color: c.shadow.withValues(alpha: 0.08),
        blurRadius: 16,
        offset: const Offset(0, 6),
      ),
    ];
  }

  static List<BoxShadow> card(BuildContext context, {Color? accent}) {
    final c = context.colors;
    if (_isDark(context)) {
      return [BoxShadow(color: (accent ?? c.saffron).withValues(alpha: 0.35), blurRadius: 24)];
    }
    return [
      BoxShadow(
        color: c.shadow.withValues(alpha: 0.12),
        blurRadius: 20,
        offset: const Offset(0, 8),
      ),
    ];
  }

  static List<BoxShadow> hero(BuildContext context, {Color? accent}) {
    final c = context.colors;
    if (_isDark(context)) {
      return [BoxShadow(color: (accent ?? c.saffron).withValues(alpha: 0.5), blurRadius: 40)];
    }
    return [
      BoxShadow(
        color: (accent ?? c.saffron).withValues(alpha: 0.2),
        blurRadius: 32,
        offset: const Offset(0, 10),
      ),
    ];
  }

  static bool _isDark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;
}
