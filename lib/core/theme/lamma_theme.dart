import 'package:animations/animations.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'lamma_colors.dart';
import 'lamma_feel.dart';
import 'lamma_icons.dart';
import 'lamma_look.dart';
import 'lamma_panes.dart';
import 'lamma_shapes.dart';
import 'lamma_typography.dart';

/// Builds the Material theme from the tokens of [look] ("Sahra Glow" for classic).
ThemeData buildLammaTheme(Brightness brightness, [LammaLook look = LammaLook.classic]) {
  final c = LammaColors.of(look, brightness);
  final feel = LammaFeel.of(look);
  final boost = feel.radiusBoost;
  final scheme = ColorScheme(
    brightness: brightness,
    primary: c.saffron,
    onPrimary: c.onSaffron,
    primaryContainer: c.surfaceRaised,
    onPrimaryContainer: c.textPrimary,
    secondary: c.coral,
    onSecondary: c.onCoral,
    secondaryContainer: c.surfaceRaised,
    onSecondaryContainer: c.textPrimary,
    tertiary: c.lilac,
    onTertiary: c.onLilac,
    tertiaryContainer: c.surfaceRaised,
    onTertiaryContainer: c.textPrimary,
    error: c.wrong,
    onError: c.onWrong,
    errorContainer: c.wrongSoft,
    onErrorContainer: c.textPrimary,
    surface: c.canvas,
    onSurface: c.textPrimary,
    surfaceContainerLowest: c.canvas,
    surfaceContainerLow: c.surface,
    surfaceContainer: c.surface,
    surfaceContainerHigh: c.surfaceRaised,
    surfaceContainerHighest: c.surfaceRaised,
    onSurfaceVariant: c.textSecondary,
    outline: c.outline,
    outlineVariant: c.outline,
    shadow: c.shadow,
    scrim: const Color(0xCC000000),
    inverseSurface: c.textPrimary,
    onInverseSurface: c.canvas,
    inversePrimary: c.saffronDeep,
    surfaceTint: Colors.transparent,
  );
  final text = LammaType.textTheme(c.textPrimary, c.textSecondary);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: c.canvas,
    canvasColor: c.canvas,
    fontFamily: LammaFonts.body,
    fontFamilyFallback: LammaFonts.fallback,
    textTheme: text,
    extensions: [c, LammaPaneSet(look), feel],
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    visualDensity: VisualDensity.standard,
    actionIconTheme: ActionIconThemeData(
      backButtonIconBuilder: (_) => const Icon(LammaIcons.back),
      closeButtonIconBuilder: (_) => const Icon(LammaIcons.close),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        // Cupertino is the only builder with the edge-swipe back gesture iOS users expect.
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.android: SharedAxisPageTransitionsBuilder(
          transitionType: SharedAxisTransitionType.horizontal,
          fillColor: Colors.transparent,
        ),
      },
    ),
    appBarTheme: AppBarTheme(
      // Set explicitly: screens pass a transparent AppBar over LammaBackground, and Flutter
      // reads transparent as dark, which gave white status-bar icons on the light theme.
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      backgroundColor: c.canvas,
      foregroundColor: c.textPrimary,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: LammaType.displaySm.copyWith(color: c.textPrimary),
    ),
    cardTheme: CardThemeData(
      color: c.surface,
      elevation: 0,
      shape: LammaShape.squircle(LammaRadius.lg + boost, side: BorderSide(color: c.outline)),
      margin: EdgeInsets.zero,
    ),
    // Selection reads like a selected chip; the default secondaryContainer is surfaceRaised,
    // which nearly matches the card behind it in the dark theme.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: c.surface,
        foregroundColor: c.textPrimary,
        selectedBackgroundColor: c.saffron,
        selectedForegroundColor: c.onSaffron,
        side: BorderSide(color: c.outlineStrong),
        textStyle: LammaType.labelLg,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.surface,
      selectedColor: c.saffron,
      side: BorderSide(color: c.outline),
      shape: const StadiumBorder(),
      labelStyle: LammaType.labelLg.copyWith(color: c.textPrimary),
      secondaryLabelStyle: LammaType.labelLg.copyWith(color: c.onSaffron),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: LammaType.bodyLg.copyWith(color: c.textMuted),
      helperStyle: LammaType.labelMd.copyWith(color: c.textMuted),
      helperMaxLines: 2,
      errorStyle: LammaType.labelMd.copyWith(color: c.wrong),
      errorMaxLines: 2,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LammaRadius.md + boost),
        borderSide: BorderSide(color: c.outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LammaRadius.md + boost),
        borderSide: BorderSide(color: c.outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LammaRadius.md + boost),
        borderSide: BorderSide(color: c.saffronText, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LammaRadius.md + boost),
        borderSide: BorderSide(color: c.wrong),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(LammaRadius.md + boost),
        borderSide: BorderSide(color: c.wrong, width: 2),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.surfaceRaised,
      contentTextStyle: LammaType.bodyMd.copyWith(color: c.textPrimary),
      actionTextColor: c.saffronText,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadius.md + boost)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(LammaRadius.xl + boost)),
      ),
      showDragHandle: true,
      dragHandleColor: c.outlineStrong,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadius.xl + boost)),
      titleTextStyle: LammaType.displaySm.copyWith(color: c.textPrimary),
      contentTextStyle: LammaType.bodyLg.copyWith(color: c.textSecondary),
    ),
    dividerTheme: DividerThemeData(color: c.outline, thickness: 1, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.saffron,
      linearTrackColor: c.outline,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onSaffron : c.textMuted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.saffron : c.surfaceRaised,
      ),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.textSecondary,
      textColor: c.textPrimary,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LammaRadius.md + boost)),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.saffronText,
      unselectedLabelColor: c.textMuted,
      indicatorColor: c.saffron,
      dividerColor: c.outline,
      labelStyle: LammaType.titleMd,
      unselectedLabelStyle: LammaType.titleMd,
    ),
  );
}
