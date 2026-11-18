import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/routes.dart';

/// Transparent app bar for pushed screens. Back pops, or goes Home when the
/// screen was opened cold from a link and there is nothing under it.
class LammaAppBar extends StatelessWidget implements PreferredSizeWidget {
  const LammaAppBar({
    super.key,
    this.title,
    this.titleWidget,
    this.actions,
    this.bottom,
    this.onBack,
    this.showBack = true,
  });

  final String? title;
  final Widget? titleWidget;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onBack;
  final bool showBack;

  /// `maybePop` so screens that guard leaving (room lobby, editors) still get
  /// their `PopScope` callback.
  static void back(BuildContext context) {
    if (context.canPop()) {
      Navigator.of(context).maybePop();
    } else {
      context.go(Routes.home);
    }
  }

  @override
  Size get preferredSize => Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      automaticallyImplyLeading: false,
      leading: showBack ? LammaBackButton(onPressed: onBack) : null,
      title: titleWidget ?? (title == null ? null : Text(title!)),
      actions: actions,
      bottom: bottom,
    );
  }
}

/// The back control for any app bar, [LammaAppBar] or a `SliverAppBar` alike:
/// [LammaAppBar.back] behind the platform's back icon.
class LammaBackButton extends StatelessWidget {
  const LammaBackButton({super.key, this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return BackButton(onPressed: onPressed ?? () => LammaAppBar.back(context));
  }
}
