import 'package:flutter/material.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';

/// Section title with an optional count badge and a "See all" link.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    required this.title,
    super.key,
    this.subtitle,
    this.leading,
    this.onSeeAll,
    this.badge,
    this.trailing,
    this.padding = const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
  });

  final String title;
  final String? subtitle;

  /// A mark before the title.
  final Widget? leading;
  final VoidCallback? onSeeAll;
  final int? badge;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (leading != null) ...[leading!, const SizedBox(width: LammaSpace.sm)],
                    Flexible(
                      child: Text(
                        title,
                        style: LammaType.displaySm.copyWith(color: c.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if ((badge ?? 0) > 0) ...[
                      const SizedBox(width: LammaSpace.sm),
                      CountBadge(count: badge!),
                    ],
                  ],
                ),
                if (subtitle != null)
                  Text(subtitle!, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
              ],
            ),
          ),
          if (trailing != null)
            trailing!
          else if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(foregroundColor: c.saffronText),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(context.l10n.seeAll, style: LammaType.labelLg),
                  const SizedBox(width: 2),
                  const Icon(LammaIcons.chevronEnd, size: LammaIconSize.xs),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Small coral pill with a number, for pending requests and the like.
class CountBadge extends StatelessWidget {
  const CountBadge({required this.count, super.key});

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: ShapeDecoration(color: c.coral, shape: LammaShape.chip),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: LammaType.labelSm.copyWith(color: c.onCoral),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      ),
    );
  }
}
