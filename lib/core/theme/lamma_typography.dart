import 'package:flutter/material.dart';

/// Bundled variable fonts: Baloo Bhaijaan 2 for display, Readex Pro for body.
abstract final class LammaFonts {
  static const String display = 'Baloo';
  static const String body = 'Readex';
  static const List<String> fallback = ['Cairo'];
}

/// Type scale. Arabic rules are baked in: zero tracking, generous line
/// heights, real weights only. Tabular figures keep animated digits still.
abstract final class LammaType {
  static TextStyle _display(double size, double weight, double height) => TextStyle(
    fontFamily: LammaFonts.display,
    fontFamilyFallback: LammaFonts.fallback,
    fontSize: size,
    fontWeight: _weight(weight),
    fontVariations: [FontVariation('wght', weight)],
    height: height,
    letterSpacing: 0,
  );

  static TextStyle _body(double size, double weight, double height) => TextStyle(
    fontFamily: LammaFonts.body,
    fontFamilyFallback: LammaFonts.fallback,
    fontSize: size,
    fontWeight: _weight(weight),
    fontVariations: [FontVariation('wght', weight)],
    height: height,
    letterSpacing: 0,
  );

  static FontWeight _weight(double w) => FontWeight.values[((w / 100).round().clamp(1, 9)) - 1];

  static final TextStyle displayXl = _display(44, 800, 1.15);
  static final TextStyle displayLg = _display(32, 800, 1.2);
  static final TextStyle displayMd = _display(24, 700, 1.25);
  static final TextStyle displaySm = _display(20, 700, 1.3);
  static final TextStyle numberScore = _display(
    56,
    800,
    1,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static final TextStyle numberTimer = _display(
    28,
    700,
    1,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  /// Counts beside their picture (streak, coins, XP): tabular so a changing number holds still.
  static final TextStyle statLg = _display(
    20,
    700,
    1.1,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static final TextStyle statMd = _body(
    14,
    600,
    1.2,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static final TextStyle statSm = _body(
    12,
    600,
    1.2,
  ).copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
  static final TextStyle titleLg = _body(18, 600, 1.5);
  static final TextStyle titleMd = _body(16, 600, 1.5);
  static final TextStyle bodyLg = _body(16, 400, 1.6);
  static final TextStyle bodyMd = _body(14, 400, 1.6);
  static final TextStyle bodySm = _body(13, 400, 1.55);
  static final TextStyle labelLg = _body(14, 500, 1.4);
  static final TextStyle labelMd = _body(12, 500, 1.4);
  static final TextStyle labelSm = _body(11, 500, 1.4);

  /// The Lamma wordmark: Arabic name in Cairo 800, Latin name tracked under it.
  static const TextStyle wordmarkArabic = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 42,
    fontWeight: FontWeight.w800,
    fontVariations: [FontVariation('wght', 800)],
    height: 1.15,
    letterSpacing: 0,
  );
  static const TextStyle wordmarkLatin = TextStyle(
    fontFamily: 'Cairo',
    fontSize: 12,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    height: 1.4,
    letterSpacing: 4,
  );

  static TextTheme textTheme(Color primary, Color secondary) => TextTheme(
    displayLarge: displayXl.copyWith(color: primary),
    displayMedium: displayLg.copyWith(color: primary),
    displaySmall: displayMd.copyWith(color: primary),
    headlineLarge: displayLg.copyWith(color: primary),
    headlineMedium: displayMd.copyWith(color: primary),
    headlineSmall: displaySm.copyWith(color: primary),
    titleLarge: titleLg.copyWith(color: primary),
    titleMedium: titleMd.copyWith(color: primary),
    titleSmall: labelLg.copyWith(color: primary),
    bodyLarge: bodyLg.copyWith(color: primary),
    bodyMedium: bodyMd.copyWith(color: primary),
    bodySmall: bodySm.copyWith(color: secondary),
    labelLarge: labelLg.copyWith(color: primary),
    labelMedium: labelMd.copyWith(color: secondary),
    labelSmall: labelSm.copyWith(color: secondary),
  );
}

extension LammaTextContext on BuildContext {
  TextTheme get text => Theme.of(this).textTheme;
}
