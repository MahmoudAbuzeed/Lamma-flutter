import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'section_header.dart';

/// Labelled row: icon tile, title, optional subtitle, then a chevron or a
/// custom trailing widget. Meant to sit inside a [RowGroup].
class LammaListRow extends StatelessWidget {
  const LammaListRow({
    required this.icon,
    required this.title,
    super.key,
    this.subtitle,
    this.subtitleLines = 2,
    this.trailing,
    this.onTap,
    this.accent,
    this.badge,
    this.danger = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// More than two only for words the player has to read whole.
  final int subtitleLines;
  final Widget? trailing;
  final VoidCallback? onTap;
  final Color? accent;
  final int? badge;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint = danger ? c.wrong : (accent ?? c.saffron);
    final showChevron = trailing == null && onTap != null;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: ShapeDecoration(
                  color: tint.withValues(alpha: 0.14),
                  shape: LammaShape.squircle(LammaRadius.sm),
                ),
                child: Icon(
                  icon,
                  size: LammaIconSize.md,
                  color: danger ? c.wrong : (accent ?? c.saffronText),
                ),
              ),
              const SizedBox(width: LammaSpace.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: LammaType.titleMd.copyWith(color: danger ? c.wrong : c.textPrimary),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: LammaType.labelMd.copyWith(color: c.textSecondary),
                        maxLines: subtitleLines,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              if ((badge ?? 0) > 0) ...[
                const SizedBox(width: LammaSpace.sm),
                CountBadge(count: badge!),
              ],
              if (trailing != null) ...[const SizedBox(width: LammaSpace.sm), trailing!],
              if (showChevron) ...[
                const SizedBox(width: LammaSpace.xs),
                Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// [LammaListRow] with a switch; tapping anywhere on the row flips it.
class LammaSwitchRow extends StatelessWidget {
  const LammaSwitchRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
    super.key,
    this.subtitle,
    this.subtitleLines = 2,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// More than two only for words the player has to read whole.
  final int subtitleLines;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: LammaListRow(
        icon: icon,
        title: title,
        subtitle: subtitle,
        subtitleLines: subtitleLines,
        onTap: () => onChanged(!value),
        trailing: Switch(value: value, onChanged: onChanged),
      ),
    );
  }
}
