import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../decor/decor_scope.dart';
import '../decor/table_top.dart';
import '../motion/ambient_sparkles.dart';

/// Page background: the night sky with a faint lantern glow at the top, and on a room's screens
/// the table its host laid ([DecorScope]).
class LammaBackground extends StatelessWidget {
  const LammaBackground({required this.child, super.key, this.accent, this.ambient = false});

  final Widget child;
  final Color? accent;

  /// Lets the look drift its decoration behind the page ([AmbientSparkles]). Never on a
  /// play or live-match screen.
  final bool ambient;

  /// The opaque colour at the top of the page. A gradient replaces BoxDecoration.color, so the
  /// glow is pre-blended onto the canvas: a translucent stop would sit on the black window.
  static Color topColor(BuildContext context, {Color? accent}) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Color.alphaBlend(
      (accent ?? c.saffron).withValues(alpha: isDark ? 0.16 : 0.10),
      c.canvas,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final glow = topColor(context, accent: accent);
    final dress = DecorScope.of(context);
    final page = dress == null ? child : TableTop(decor: dress.table, child: child);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -1.1),
          radius: 1.2,
          colors: [glow, c.canvas],
        ),
      ),
      child: ambient
          ? Stack(
              children: [
                const Positioned.fill(child: AmbientSparkles()),
                page,
              ],
            )
          : page,
    );
  }
}

/// Keeps scrolled content from showing through the status bar on screens without an app bar.
class StatusBarScrim extends StatelessWidget {
  const StatusBarScrim({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final color = LammaBackground.topColor(context);
    return Stack(
      children: [
        child,
        PositionedDirectional(
          top: 0,
          start: 0,
          end: 0,
          height: top + LammaSpace.sm,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, top / (top + LammaSpace.sm), 1],
                  colors: [color, color, color.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Fades scrolled content into the page under a floating bottom bar, so nothing shows through
/// around the dock. Expects a body that extends under the bar, where the bottom padding is
/// the bar's height.
class BottomBarScrim extends StatelessWidget {
  const BottomBarScrim({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bar = MediaQuery.paddingOf(context).bottom;
    final color = context.colors.canvas;
    return Stack(
      children: [
        child,
        PositionedDirectional(
          bottom: 0,
          start: 0,
          end: 0,
          height: bar + LammaSpace.xl,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.5, 1],
                  colors: [color.withValues(alpha: 0), color.withValues(alpha: 0.92), color],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Scaffold with the background and sane defaults for this app.
class LammaScaffold extends StatelessWidget {
  const LammaScaffold({
    required this.body,
    super.key,
    this.appBar,
    this.bottom,
    this.accent,
    this.resizeToAvoidBottomInset,
    this.floatingActionButton,
    this.ambient = false,
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottom;
  final Color? accent;
  final bool? resizeToAvoidBottomInset;
  final Widget? floatingActionButton;

  /// See [LammaBackground.ambient].
  final bool ambient;

  @override
  Widget build(BuildContext context) {
    return LammaBackground(
      accent: accent,
      ambient: ambient,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: appBar,
        body: body,
        bottomNavigationBar: bottom,
        resizeToAvoidBottomInset: resizeToAvoidBottomInset,
        floatingActionButton: floatingActionButton,
      ),
    );
  }
}
