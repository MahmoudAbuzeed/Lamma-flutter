import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Page background: the night sky with a faint lantern glow at the top.
class LammaBackground extends StatelessWidget {
  const LammaBackground({required this.child, super.key, this.accent});

  final Widget child;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.canvas,
        gradient: RadialGradient(
          center: const Alignment(0, -1.1),
          radius: 1.2,
          colors: [
            (accent ?? c.saffron).withValues(alpha: isDark ? 0.16 : 0.22),
            c.canvas,
          ],
        ),
      ),
      child: child,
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
  });

  final Widget body;
  final PreferredSizeWidget? appBar;
  final Widget? bottom;
  final Color? accent;
  final bool? resizeToAvoidBottomInset;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    return LammaBackground(
      accent: accent,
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
