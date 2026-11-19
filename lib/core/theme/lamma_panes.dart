import 'package:flutter/material.dart';

/// The colours a glass pane comes in. Like the panes of a lantern they are the same by day
/// and by night; only the shadow under them follows the theme.
enum PaneHue { teal, night, amber, ember, ruby, rose, amethyst, indigo, sapphire, emerald, slate }

/// One pane: a two-stop gradient lit by [glow], with [on] for anything drawn on it.
@immutable
class PanePalette {
  const PanePalette({
    required this.top,
    required this.bottom,
    required this.glow,
    this.on = LammaPanes.cream,
  });

  final Color top;
  final Color bottom;

  /// The light inside the pane, painted as a soft radial behind the artwork.
  final Color glow;

  /// Text and icons; 4.5:1 against both [top] and [bottom].
  final Color on;

  /// Secondary text on the pane.
  Color get onMuted => on.withValues(alpha: 0.8);

  /// A chip or hairline on the pane.
  Color get onFaint => on.withValues(alpha: 0.16);

  LinearGradient get gradient => LinearGradient(
    begin: AlignmentDirectional.topStart,
    end: AlignmentDirectional.bottomEnd,
    colors: [top, bottom],
  );
}

abstract final class LammaPanes {
  static const Color cream = Color(0xFFFFF6E5);

  /// Text on amber: the amber pane and the accent button.
  static const Color ink = Color(0xFF2E1C00);

  static const Map<PaneHue, PanePalette> _all = {
    PaneHue.teal: PanePalette(
      top: Color(0xFF16756B),
      bottom: Color(0xFF0F5A52),
      glow: Color(0xFFEDA445),
    ),
    PaneHue.night: PanePalette(
      top: Color(0xFF135C55),
      bottom: Color(0xFF0B3B36),
      glow: Color(0xFFEDA445),
    ),
    PaneHue.amber: PanePalette(
      top: Color(0xFFF5B95C),
      bottom: Color(0xFFE5932B),
      glow: Color(0xFFFFE3AE),
      on: ink,
    ),
    PaneHue.ember: PanePalette(
      top: Color(0xFFB84B18),
      bottom: Color(0xFF8A2F12),
      glow: Color(0xFFFFC53D),
    ),
    PaneHue.ruby: PanePalette(
      top: Color(0xFFC2413C),
      bottom: Color(0xFF8E2330),
      glow: Color(0xFFFF9F80),
    ),
    PaneHue.rose: PanePalette(
      top: Color(0xFFC23A6B),
      bottom: Color(0xFF8C2350),
      glow: Color(0xFFFFB3C7),
    ),
    PaneHue.amethyst: PanePalette(
      top: Color(0xFF6C58C9),
      bottom: Color(0xFF4A3796),
      glow: Color(0xFFB8A6FF),
    ),
    PaneHue.indigo: PanePalette(
      top: Color(0xFF3F57C4),
      bottom: Color(0xFF2A3A8F),
      glow: Color(0xFF8EC5FF),
    ),
    PaneHue.sapphire: PanePalette(
      top: Color(0xFF237489),
      bottom: Color(0xFF164E66),
      glow: Color(0xFF8FE0CF),
    ),
    PaneHue.emerald: PanePalette(
      top: Color(0xFF12773F),
      bottom: Color(0xFF0B5630),
      glow: Color(0xFFF9C877),
    ),
    PaneHue.slate: PanePalette(
      top: Color(0xFF3E5450),
      bottom: Color(0xFF26383A),
      glow: Color(0xFF8FE0CF),
    ),
  };

  static PanePalette of(PaneHue hue) => _all[hue]!;

  /// A stable hue for content with no hue of its own (an unknown category, a user-made mode).
  static PaneHue pick(String seed) {
    const pool = [
      PaneHue.sapphire,
      PaneHue.amethyst,
      PaneHue.ruby,
      PaneHue.emerald,
      PaneHue.indigo,
      PaneHue.rose,
      PaneHue.ember,
      PaneHue.teal,
    ];
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    return pool[hash % pool.length];
  }
}
