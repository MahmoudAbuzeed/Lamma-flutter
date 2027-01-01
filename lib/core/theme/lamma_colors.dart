import 'package:flutter/material.dart';

import 'lamma_look.dart';

/// League tiers in the order the backend ranks them.
enum LeagueTier { bronze, silver, gold, platinum, diamond }

/// Three-stop palette of a league emblem.
class TierPalette {
  const TierPalette(this.base, this.hi, this.lo);

  final Color base;
  final Color hi;
  final Color lo;
}

/// The Lamma mark's own colours, fixed across themes: the splash, the app icon
/// and anywhere the logo sits on its brand ground.
abstract final class LammaBrand {
  static const Color teal = Color(0xFF16756B);
  static const Color tealDeep = Color(0xFF1C6158);
  static const Color friend = Color(0xFF3BA893);
  static const Color backFriend = Color(0xFF2B887D);
  static const Color amber = Color(0xFFEDA445);
  static const Color amberDeep = Color(0xFFAD7720);
  static const Color cream = Color(0xFFFFF6E5);
}

/// The pens of «ارسم وخمّن», by the number the server knows them by. They are ink on white
/// paper in every look, so a drawing is the same on every phone; the last one is the rubber.
abstract final class LammaInk {
  static const List<Color> pens = [
    Color(0xFF1B1B1B),
    Color(0xFFD8345F),
    Color(0xFFE8821E),
    Color(0xFFF2C230),
    Color(0xFF2C9A4B),
    Color(0xFF2A6FDB),
    Color(0xFF8A5A34),
    Color(0xFFFFFFFF),
  ];
}

/// The Sign in with Google button's colours, fixed by Google's branding rules
/// in every look: white in the light theme, near-black in the dark one.
abstract final class GoogleBrand {
  static const Color lightFace = Color(0xFFFFFFFF);
  static const Color lightStroke = Color(0xFF747775);
  static const Color lightText = Color(0xFF1F1F1F);
  static const Color darkFace = Color(0xFF131314);
  static const Color darkStroke = Color(0xFF8E918F);
  static const Color darkText = Color(0xFFE3E3E3);
}

/// Sign in with Apple's colours: black on a light screen, white on a dark one.
abstract final class AppleBrand {
  static const Color black = Color(0xFF000000);
  static const Color white = Color(0xFFFFFFFF);
}

/// "Sahra Glow" tokens, drawn from the Lamma mark: brand teal and the friend
/// greens on white, a deep-teal dark theme, and amber for coins, the lantern and
/// warnings. Light is the default. Teal never means "right": correct is its own
/// green, wrong is rose.
@immutable
class LammaColors extends ThemeExtension<LammaColors> {
  const LammaColors({
    required this.canvas,
    required this.surface,
    required this.surfaceRaised,
    required this.surfaceGlass,
    required this.outline,
    required this.outlineStrong,
    required this.hairline,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.saffron,
    required this.saffronDeep,
    required this.saffronText,
    required this.onSaffron,
    required this.coral,
    required this.onCoral,
    required this.lilac,
    required this.onLilac,
    required this.lagoon,
    required this.correct,
    required this.correctSoft,
    required this.onCorrect,
    required this.wrong,
    required this.wrongSoft,
    required this.onWrong,
    required this.flameStart,
    required this.flameMid,
    required this.flameEnd,
    required this.flameText,
    required this.xp,
    required this.xpSparkle,
    required this.coin,
    required this.coinText,
    required this.coinShade,
    required this.coinShine,
    required this.timerSafe,
    required this.timerWarn,
    required this.timerDanger,
    required this.shadow,
  });

  final Color canvas;
  final Color surface;
  final Color surfaceRaised;
  final Color surfaceGlass;
  final Color outline;
  final Color outlineStrong;

  /// The edge of a paper card, softer than [outline] because the card also casts a shadow.
  final Color hairline;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;

  /// Brand primary: the teal of buttons, selection, progress and the glow.
  final Color saffron;
  final Color saffronDeep;
  final Color saffronText;
  final Color onSaffron;
  final Color coral;
  final Color onCoral;
  final Color lilac;
  final Color onLilac;
  final Color lagoon;
  final Color correct;
  final Color correctSoft;
  final Color onCorrect;
  final Color wrong;
  final Color wrongSoft;
  final Color onWrong;
  final Color flameStart;
  final Color flameMid;
  final Color flameEnd;

  /// The streak flame as text: flameMid in the dark theme, a deeper ember in light.
  final Color flameText;
  final Color xp;
  final Color xpSparkle;
  final Color coin;

  /// Coin amounts as text: coin in the dark theme, a dark gold in light.
  final Color coinText;
  final Color coinShade;
  final Color coinShine;
  final Color timerSafe;
  final Color timerWarn;
  final Color timerDanger;

  /// Warm shadow color used by the light theme's elevation.
  final Color shadow;

  static const LammaColors dark = LammaColors(
    canvas: Color(0xFF0D1514),
    surface: Color(0xFF142120),
    surfaceRaised: Color(0xFF1C2E2C),
    surfaceGlass: Color(0x0FFFFFFF),
    outline: Color(0x29FFFFFF),
    outlineStrong: Color(0x66FFFFFF),
    hairline: Color(0x24FFFFFF),
    textPrimary: Color(0xFFE6EFED),
    textSecondary: Color(0xFF9DB0AC),
    textMuted: Color(0xFF839A96),
    saffron: Color(0xFF3BA893),
    saffronDeep: Color(0xFF2B887D),
    saffronText: Color(0xFF5FD3BF),
    onSaffron: Color(0xFF06231F),
    coral: Color(0xFFFF9F80),
    onCoral: Color(0xFF3A1A0E),
    lilac: Color(0xFFB8A6FF),
    onLilac: Color(0xFF1B0A3D),
    lagoon: Color(0xFF8FE0CF),
    correct: Color(0xFF4ADE80),
    correctSoft: Color(0x2E4ADE80),
    onCorrect: Color(0xFF052E16),
    wrong: Color(0xFFFF7088),
    wrongSoft: Color(0x2EFF7088),
    onWrong: Color(0xFF2E0510),
    flameStart: Color(0xFFFFC53D),
    flameMid: Color(0xFFFF7A1A),
    flameEnd: Color(0xFFFF2D55),
    flameText: Color(0xFFFF7A1A),
    xp: Color(0xFFB8A6FF),
    xpSparkle: Color(0xFFE6DDFF),
    coin: Color(0xFFEDA445),
    coinText: Color(0xFFF9C877),
    coinShade: Color(0xFFAD7720),
    coinShine: Color(0xFFFFE3AE),
    timerSafe: Color(0xFF4ADE80),
    timerWarn: Color(0xFFF9C877),
    timerDanger: Color(0xFFFF7088),
    shadow: Color(0x66000000),
  );

  static const LammaColors light = LammaColors(
    canvas: Color(0xFFEFF4F3),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFDDEFEA),
    surfaceGlass: Color(0x0A13201E),
    outline: Color(0x2913201E),
    outlineStrong: Color(0x8013201E),
    hairline: Color(0x1413201E),
    textPrimary: Color(0xFF13201E),
    textSecondary: Color(0xFF4E5E5B),
    textMuted: Color(0xFF5C6D69),
    saffron: Color(0xFF16756B),
    saffronDeep: Color(0xFF0F5A52),
    saffronText: Color(0xFF16756B),
    onSaffron: Color(0xFFFFF6E5),
    coral: Color(0xFFE8775A),
    onCoral: Color(0xFF3A1A0E),
    lilac: Color(0xFF6C58C9),
    onLilac: Color(0xFFFFFFFF),
    lagoon: Color(0xFF237489),
    correct: Color(0xFF12773F),
    correctSoft: Color(0x1F12773F),
    onCorrect: Color(0xFFFFFFFF),
    wrong: Color(0xFFC0304A),
    wrongSoft: Color(0x1AC0304A),
    onWrong: Color(0xFFFFFFFF),
    flameStart: Color(0xFFFFC53D),
    flameMid: Color(0xFFFF7A1A),
    flameEnd: Color(0xFFFF2D55),
    flameText: Color(0xFFB33D00),
    xp: Color(0xFF6C58C9),
    xpSparkle: Color(0xFFCFC5F5),
    coin: Color(0xFFEDA445),
    coinText: Color(0xFF8A5A00),
    coinShade: Color(0xFFAD7720),
    coinShine: Color(0xFFFFE3AE),
    timerSafe: Color(0xFF12773F),
    timerWarn: Color(0xFFAD7720),
    timerDanger: Color(0xFFC0304A),
    shadow: Color(0x1F13201E),
  );

  /// Blossom by day: raspberry-pink and violet on blush white. Pink never means "wrong":
  /// wrong is an orange-red far enough round the wheel from the pink primary.
  static const LammaColors blossomLight = LammaColors(
    canvas: Color(0xFFFFF4F8),
    surface: Color(0xFFFFFFFF),
    surfaceRaised: Color(0xFFFCE3EF),
    surfaceGlass: Color(0x0A2E1028),
    outline: Color(0x292E1028),
    outlineStrong: Color(0x802E1028),
    hairline: Color(0x142E1028),
    textPrimary: Color(0xFF2E1028),
    textSecondary: Color(0xFF5E3F57),
    textMuted: Color(0xFF6E4D66),
    saffron: Color(0xFFC2187A),
    saffronDeep: Color(0xFF9C1162),
    saffronText: Color(0xFFB0156B),
    onSaffron: Color(0xFFFFF6FA),
    coral: Color(0xFFF07F6A),
    onCoral: Color(0xFF3A1408),
    lilac: Color(0xFF7E3FC8),
    onLilac: Color(0xFFFFFFFF),
    lagoon: Color(0xFF5468D4),
    correct: Color(0xFF12773F),
    correctSoft: Color(0x1F12773F),
    onCorrect: Color(0xFFFFFFFF),
    wrong: Color(0xFFC0390B),
    wrongSoft: Color(0x1AC0390B),
    onWrong: Color(0xFFFFFFFF),
    flameStart: Color(0xFFFFC53D),
    flameMid: Color(0xFFFF7A1A),
    flameEnd: Color(0xFFFF2D55),
    flameText: Color(0xFFB33D00),
    xp: Color(0xFF7E3FC8),
    xpSparkle: Color(0xFFE4CCFF),
    coin: Color(0xFFEDA445),
    coinText: Color(0xFF8A5A00),
    coinShade: Color(0xFFAD7720),
    coinShine: Color(0xFFFFE3AE),
    timerSafe: Color(0xFF12773F),
    timerWarn: Color(0xFFAD7720),
    timerDanger: Color(0xFFC0390B),
    shadow: Color(0x1F5C1A48),
  );

  /// Blossom by night: deep plum with glowing pink and lilac.
  static const LammaColors blossomDark = LammaColors(
    canvas: Color(0xFF1A0F1C),
    surface: Color(0xFF241628),
    surfaceRaised: Color(0xFF321E37),
    surfaceGlass: Color(0x0FFFFFFF),
    outline: Color(0x29FFFFFF),
    outlineStrong: Color(0x66FFFFFF),
    hairline: Color(0x24FFFFFF),
    textPrimary: Color(0xFFF6E8F2),
    textSecondary: Color(0xFFCBAFC3),
    textMuted: Color(0xFFB597AC),
    saffron: Color(0xFFF06BAA),
    saffronDeep: Color(0xFFD04A8C),
    saffronText: Color(0xFFFF8CC6),
    onSaffron: Color(0xFF33061C),
    coral: Color(0xFFFF9F80),
    onCoral: Color(0xFF3A1A0E),
    lilac: Color(0xFFC9A6FF),
    onLilac: Color(0xFF1B0A3D),
    lagoon: Color(0xFFA9B4FF),
    correct: Color(0xFF4ADE80),
    correctSoft: Color(0x2E4ADE80),
    onCorrect: Color(0xFF052E16),
    wrong: Color(0xFFFF8355),
    wrongSoft: Color(0x2EFF8355),
    onWrong: Color(0xFF2E0E05),
    flameStart: Color(0xFFFFC53D),
    flameMid: Color(0xFFFF7A1A),
    flameEnd: Color(0xFFFF2D55),
    flameText: Color(0xFFFF7A1A),
    xp: Color(0xFFC9A6FF),
    xpSparkle: Color(0xFFEEDDFF),
    coin: Color(0xFFEDA445),
    coinText: Color(0xFFF9C877),
    coinShade: Color(0xFFAD7720),
    coinShine: Color(0xFFFFE3AE),
    timerSafe: Color(0xFF4ADE80),
    timerWarn: Color(0xFFF9C877),
    timerDanger: Color(0xFFFF8355),
    shadow: Color(0x66000000),
  );

  static LammaColors of(LammaLook look, Brightness brightness) => switch ((look, brightness)) {
    (LammaLook.classic, Brightness.light) => light,
    (LammaLook.classic, Brightness.dark) => dark,
    (LammaLook.blossom, Brightness.light) => blossomLight,
    (LammaLook.blossom, Brightness.dark) => blossomDark,
  };

  static const Map<LeagueTier, TierPalette> tiers = {
    LeagueTier.bronze: TierPalette(Color(0xFFD08A4E), Color(0xFFF0B98A), Color(0xFF7A4A22)),
    LeagueTier.silver: TierPalette(Color(0xFFBCC6D4), Color(0xFFEEF2F7), Color(0xFF6F7B8C)),
    LeagueTier.gold: TierPalette(Color(0xFFFFC83D), Color(0xFFFFE9A3), Color(0xFFA8711A)),
    LeagueTier.platinum: TierPalette(Color(0xFF8EE3DC), Color(0xFFDFFFFB), Color(0xFF2E8F88)),
    LeagueTier.diamond: TierPalette(Color(0xFF8EC5FF), Color(0xFFE3F1FF), Color(0xFF3F6BD8)),
  };

  static const List<Color> diamondPrism = [Color(0xFF8EC5FF), Color(0xFFC9A4FF), Color(0xFF8EF0E0)];

  /// Confetti palette: saffron, coral, mint, lilac, white.
  List<Color> get celebration => [saffron, coral, correct, lilac, const Color(0xFFFFFFFF)];

  List<Color> get flameGradient => [flameStart, flameMid, flameEnd];

  Color difficulty(String? wire) => switch (wire) {
    'EASY' => correct,
    'MEDIUM' => timerWarn,
    'HARD' => coral,
    'EXPERT' => lilac,
    _ => textMuted,
  };

  Color timerFor(double fraction, {bool lastSeconds = false}) {
    if (lastSeconds || fraction < 0.2) return timerDanger;
    if (fraction < 0.5) return timerWarn;
    return timerSafe;
  }

  static TierPalette tier(String? wire) => switch (wire) {
    'SILVER' => tiers[LeagueTier.silver]!,
    'GOLD' => tiers[LeagueTier.gold]!,
    'PLATINUM' => tiers[LeagueTier.platinum]!,
    'DIAMOND' => tiers[LeagueTier.diamond]!,
    _ => tiers[LeagueTier.bronze]!,
  };

  @override
  LammaColors copyWith() => this;

  @override
  LammaColors lerp(ThemeExtension<LammaColors>? other, double t) {
    if (other is! LammaColors) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return LammaColors(
      canvas: l(canvas, other.canvas),
      surface: l(surface, other.surface),
      surfaceRaised: l(surfaceRaised, other.surfaceRaised),
      surfaceGlass: l(surfaceGlass, other.surfaceGlass),
      outline: l(outline, other.outline),
      outlineStrong: l(outlineStrong, other.outlineStrong),
      hairline: l(hairline, other.hairline),
      textPrimary: l(textPrimary, other.textPrimary),
      textSecondary: l(textSecondary, other.textSecondary),
      textMuted: l(textMuted, other.textMuted),
      saffron: l(saffron, other.saffron),
      saffronDeep: l(saffronDeep, other.saffronDeep),
      saffronText: l(saffronText, other.saffronText),
      onSaffron: l(onSaffron, other.onSaffron),
      coral: l(coral, other.coral),
      onCoral: l(onCoral, other.onCoral),
      lilac: l(lilac, other.lilac),
      onLilac: l(onLilac, other.onLilac),
      lagoon: l(lagoon, other.lagoon),
      correct: l(correct, other.correct),
      correctSoft: l(correctSoft, other.correctSoft),
      onCorrect: l(onCorrect, other.onCorrect),
      wrong: l(wrong, other.wrong),
      wrongSoft: l(wrongSoft, other.wrongSoft),
      onWrong: l(onWrong, other.onWrong),
      flameStart: l(flameStart, other.flameStart),
      flameMid: l(flameMid, other.flameMid),
      flameEnd: l(flameEnd, other.flameEnd),
      flameText: l(flameText, other.flameText),
      xp: l(xp, other.xp),
      xpSparkle: l(xpSparkle, other.xpSparkle),
      coin: l(coin, other.coin),
      coinText: l(coinText, other.coinText),
      coinShade: l(coinShade, other.coinShade),
      coinShine: l(coinShine, other.coinShine),
      timerSafe: l(timerSafe, other.timerSafe),
      timerWarn: l(timerWarn, other.timerWarn),
      timerDanger: l(timerDanger, other.timerDanger),
      shadow: l(shadow, other.shadow),
    );
  }
}

extension LammaColorsContext on BuildContext {
  LammaColors get colors => Theme.of(this).extension<LammaColors>() ?? LammaColors.dark;
}
