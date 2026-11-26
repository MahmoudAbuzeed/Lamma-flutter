import 'package:flutter/material.dart';

import 'lamma_look.dart';

/// The colours a glass pane comes in. Like the panes of a lantern they are the same by day
/// and by night; only the shadow under them follows the theme. The look recolours them: a
/// hue names a pane's role (teal is the brand pane), and Blossom draws each role in its own
/// pink and purple glass.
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

  static const Map<PaneHue, PanePalette> _classic = {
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

  static const Map<PaneHue, PanePalette> _blossom = {
    PaneHue.teal: PanePalette(
      top: Color(0xFFC2187A),
      bottom: Color(0xFF8E1260),
      glow: Color(0xFFFFB3D9),
    ),
    PaneHue.night: PanePalette(
      top: Color(0xFF6A1F5C),
      bottom: Color(0xFF431339),
      glow: Color(0xFFFF8CC6),
    ),
    PaneHue.amber: PanePalette(
      top: Color(0xFFF5B95C),
      bottom: Color(0xFFE5932B),
      glow: Color(0xFFFFE3AE),
      on: ink,
    ),
    PaneHue.ember: PanePalette(
      top: Color(0xFFFFB59E),
      bottom: Color(0xFFF28C78),
      glow: Color(0xFFFFE8DE),
      on: Color(0xFF3A1408),
    ),
    PaneHue.ruby: PanePalette(
      top: Color(0xFFC8383F),
      bottom: Color(0xFF962030),
      glow: Color(0xFFFFC2B3),
    ),
    PaneHue.rose: PanePalette(
      top: Color(0xFFC23A6B),
      bottom: Color(0xFF8C2350),
      glow: Color(0xFFFFB3C7),
    ),
    PaneHue.amethyst: PanePalette(
      top: Color(0xFF6C58C9),
      bottom: Color(0xFF4A3796),
      glow: Color(0xFFE4CCFF),
    ),
    PaneHue.indigo: PanePalette(
      top: Color(0xFF7C4DDB),
      bottom: Color(0xFF5A32B0),
      glow: Color(0xFFE4CCFF),
    ),
    PaneHue.sapphire: PanePalette(
      top: Color(0xFF5468D4),
      bottom: Color(0xFF3A47A8),
      glow: Color(0xFFC9D3FF),
    ),
    PaneHue.emerald: PanePalette(
      top: Color(0xFF0F7A5F),
      bottom: Color(0xFF0A5744),
      glow: Color(0xFFFFD6EA),
    ),
    PaneHue.slate: PanePalette(
      top: Color(0xFF7A4F72),
      bottom: Color(0xFF573752),
      glow: Color(0xFFFFB3D9),
    ),
  };

  static PanePalette of(PaneHue hue, [LammaLook look = LammaLook.classic]) =>
      (look == LammaLook.blossom ? _blossom : _classic)[hue]!;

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

/// The pane colours of the current look, carried by the theme so every pane follows it.
@immutable
class LammaPaneSet extends ThemeExtension<LammaPaneSet> {
  const LammaPaneSet(this.look);

  final LammaLook look;

  PanePalette operator [](PaneHue hue) => LammaPanes.of(hue, look);

  @override
  LammaPaneSet copyWith({LammaLook? look}) => LammaPaneSet(look ?? this.look);

  @override
  LammaPaneSet lerp(ThemeExtension<LammaPaneSet>? other, double t) =>
      other is LammaPaneSet && t >= 0.5 ? other : this;
}

extension LammaPaneContext on BuildContext {
  /// The palette of [hue] in the current look. Widgets read panes only through this.
  PanePalette pane(PaneHue hue) =>
      (Theme.of(this).extension<LammaPaneSet>() ?? const LammaPaneSet(LammaLook.classic))[hue];
}
