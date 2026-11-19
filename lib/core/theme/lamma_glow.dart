import 'package:flutter/material.dart';

import 'lamma_colors.dart';
import 'lamma_panes.dart';

/// Elevation presets: colored glow in the dark theme, warm shadow in light.
/// At most one [hero] per screen; never animate a glow on a play screen.
abstract final class LammaGlow {
  static List<BoxShadow> none() => const [];

  /// Paper resting on the page: a contact line and a short soft drop. Small enough to paint
  /// on every card; the dark theme separates paper by tone and hairline instead.
  static List<BoxShadow> paper(BuildContext context) {
    if (_isDark(context)) return const [];
    final c = context.colors;
    return [
      BoxShadow(color: c.shadow.withValues(alpha: 0.05), blurRadius: 2, offset: const Offset(0, 1)),
      BoxShadow(
        color: c.shadow.withValues(alpha: 0.06),
        blurRadius: 14,
        offset: const Offset(0, 6),
      ),
    ];
  }

  /// The pool of coloured light a glass pane throws under itself.
  static List<BoxShadow> pane(BuildContext context, PanePalette pane, {bool hero = false}) {
    if (_isDark(context)) {
      return [
        BoxShadow(
          color: pane.top.withValues(alpha: hero ? 0.45 : 0.3),
          blurRadius: hero ? 32 : 18,
        ),
      ];
    }
    return [
      BoxShadow(
        color: pane.bottom.withValues(alpha: hero ? 0.32 : 0.24),
        blurRadius: hero ? 28 : 16,
        offset: Offset(0, hero ? 12 : 8),
      ),
    ];
  }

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
