import 'package:flutter/painting.dart';

/// The colours of the decor coins buy. A decor is the same thing on every
/// phone, like the ink of a drawing, so these do not follow the theme.
abstract final class DecorArt {
  static const List<Color> beads = [
    Color(0xFF17A398),
    Color(0xFFF2A541),
    Color(0xFFE4572E),
    Color(0xFF6C63C7),
    Color(0xFFF7E7CE),
  ];
  static const Color shine = Color(0xB3FFFFFF);

  static const Color leaf = Color(0xFF3E8E5A);
  static const Color petal = Color(0xFFFFFFFF);
  static const Color petalEdge = Color(0xFF8FB39A);
  static const Color pollen = Color(0xFFF5C445);

  static const Color gold = Color(0xFFE2A93B);
  static const Color goldDeep = Color(0xFFA86F1B);
  static const Color goldLight = Color(0xFFFFE6A6);
  static const List<Color> goldSweep = [
    goldDeep,
    goldLight,
    gold,
    goldDeep,
    goldLight,
    gold,
    goldDeep,
  ];

  static const List<Color> glass = [Color(0xFFD8405B), Color(0xFF17A398), Color(0xFFF2A541)];
  static const Color flame = Color(0xFFFFD27A);

  static const Color gingham = Color(0xFFD8405B);
  static const Color copper = Color(0xFFB8733A);
  static const Color copperLight = Color(0xFFF0C08E);
  static const Color night = Color(0xFF2B2F77);
  static const Color nightLight = Color(0xFF6D74C9);
  static const Color moon = Color(0xFFFFEFC2);
  static const List<Color> khayamiya = [
    Color(0xFFC23B4B),
    Color(0xFF1E6F9F),
    Color(0xFF2F8F6B),
    Color(0xFFE2A93B),
  ];

  static const List<Color> balloons = [
    Color(0xFFE4572E),
    Color(0xFF17A398),
    Color(0xFFF2A541),
    Color(0xFF6C63C7),
    Color(0xFFE56B9F),
  ];
  static const List<Color> roses = [Color(0xFFE56B9F), Color(0xFFD8405B), Color(0xFFFFC2D6)];
  static const List<Color> sparks = [
    Color(0xFFF2A541),
    Color(0xFF1FB5A8),
    Color(0xFFE4496A),
    Color(0xFF7C72E0),
  ];
}
