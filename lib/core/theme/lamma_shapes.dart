import 'package:flutter/material.dart';

/// Radii and the squishy superellipse shapes.
abstract final class LammaRadius {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 20;
  static const double xl = 28;
  static const double pill = 999;

  /// Radius of a shape set [inset] inside a shape of radius [outer], so both corners stay
  /// concentric.
  static double inner(double outer, double inset) => (outer - inset).clamp(xs, outer);
}

abstract final class LammaIconSize {
  static const double xs = 14;
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 28;
}

abstract final class LammaShape {
  static ShapeBorder squircle(double radius, {BorderSide side = BorderSide.none}) =>
      RoundedSuperellipseBorder(borderRadius: BorderRadius.circular(radius), side: side);

  static ShapeBorder card({BorderSide side = BorderSide.none}) =>
      squircle(LammaRadius.lg, side: side);

  static ShapeBorder hero({BorderSide side = BorderSide.none}) =>
      squircle(LammaRadius.xl, side: side);

  static ShapeBorder button({BorderSide side = BorderSide.none, double boost = 0}) =>
      squircle(LammaRadius.md + boost, side: side);

  static const ShapeBorder chip = StadiumBorder();
}

abstract final class LammaSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Horizontal page gutter.
  static const double gutter = 16;
}
