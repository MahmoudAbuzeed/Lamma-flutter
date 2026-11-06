import 'package:flutter/animation.dart';

/// Durations and curves. Celebrations may overshoot; feedback never does.
abstract final class Motion {
  static const Duration instant = Duration(milliseconds: 80);
  static const Duration fast = Duration(milliseconds: 140);
  static const Duration snappy = Duration(milliseconds: 180);
  static const Duration base = Duration(milliseconds: 240);
  static const Duration enter = Duration(milliseconds: 320);
  static const Duration bouncy = Duration(milliseconds: 420);
  static const Duration slow = Duration(milliseconds: 600);
  static const Duration celebrate = Duration(milliseconds: 900);
  static const Duration reveal = Duration(milliseconds: 1200);

  static const Curve standard = Curves.easeOutCubic;
  static const Curve emphasized = Cubic(0.2, 0, 0, 1);
  static const Curve exit = Curves.easeInCubic;
  static const Curve overshoot = Cubic(0.34, 1.56, 0.64, 1);
  static const Curve springy = ElasticOutCurve(0.7);
  static const Curve expo = Curves.easeOutExpo;
  static const Curve back = Curves.easeOutBack;

  static const Duration staggerItem = Duration(milliseconds: 40);
  static const Duration staggerChip = Duration(milliseconds: 30);
  static const int staggerCap = 8;

  /// Delay of the n-th item in an entrance stagger, capped so long lists do
  /// not wait on their tail.
  static Duration stagger(int index, {Duration step = staggerItem}) =>
      step * (index < staggerCap ? index : staggerCap);
}
