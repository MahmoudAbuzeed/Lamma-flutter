import 'package:flutter/material.dart';

import 'lamma_look.dart';

/// What a celebration rains.
enum ConfettiShape { paper, hearts }

/// How the current look moves and rounds off, beside its colours. Every decoration it turns
/// on still waits for `MotionScale.decor`.
@immutable
class LammaFeel extends ThemeExtension<LammaFeel> {
  const LammaFeel({
    required this.radiusBoost,
    required this.pressDepth,
    required this.releaseCurve,
    required this.releaseDuration,
    required this.ambient,
    required this.confetti,
    required this.sparkleOnCorrect,
    required this.mascotCharm,
  });

  /// Added to the radius of cards, panes, buttons and sheets.
  final double radiusBoost;

  /// Multiplies how far a pressed control sinks.
  final double pressDepth;

  /// How it comes back up, as the reverse curve of a 0..1 press. Values below 0 lift the
  /// control past its resting size.
  final Curve releaseCurve;
  final Duration releaseDuration;

  /// Hearts and sparkles drifting behind the screens that ask for them.
  final bool ambient;
  final ConfettiShape confetti;

  /// A twinkle where a right answer lands.
  final bool sparkleOnCorrect;

  /// A glow behind the mascot and a heart pop on her happy moods.
  final bool mascotCharm;

  static const LammaFeel classic = LammaFeel(
    radiusBoost: 0,
    pressDepth: 1,
    releaseCurve: Curves.easeOutBack,
    releaseDuration: Duration(milliseconds: 180),
    ambient: false,
    confetti: ConfettiShape.paper,
    sparkleOnCorrect: false,
    mascotCharm: false,
  );

  static const LammaFeel blossom = LammaFeel(
    radiusBoost: 4,
    pressDepth: 2,
    releaseCurve: FlippedCurve(ElasticOutCurve(0.55)),
    releaseDuration: Duration(milliseconds: 520),
    ambient: true,
    confetti: ConfettiShape.hearts,
    sparkleOnCorrect: true,
    mascotCharm: true,
  );

  static LammaFeel of(LammaLook look) => switch (look) {
    LammaLook.classic => classic,
    LammaLook.blossom => blossom,
  };

  @override
  LammaFeel copyWith() => this;

  @override
  LammaFeel lerp(ThemeExtension<LammaFeel>? other, double t) =>
      other is LammaFeel && t >= 0.5 ? other : this;
}

extension LammaFeelContext on BuildContext {
  LammaFeel get feel => Theme.of(this).extension<LammaFeel>() ?? LammaFeel.classic;
}
