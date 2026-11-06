import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Title block at the top of a tab root. Carries its own safe area and gutter.
class PageHeader extends StatelessWidget {
  const PageHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.actions = const [],
    this.large = true,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget> actions;

  /// Smaller title for headers that share the row with a leading avatar.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.md,
        ),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: LammaSpace.md)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: (large ? LammaType.displayLg : LammaType.displayMd).copyWith(
                      color: c.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (subtitle != null)
                    Text(subtitle!, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
                ],
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}
