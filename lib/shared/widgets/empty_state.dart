import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'lamma_button.dart';
import 'mascot.dart';

/// Nour with a line of copy and, when there is something to do, one button.
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.title,
    super.key,
    this.mood = MascotMood.idle,
    this.body,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.mascotSize = 100,
  });

  final String title;
  final MascotMood mood;
  final String? body;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final double mascotSize;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl, vertical: LammaSpace.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Mascot(size: mascotSize, mood: mood),
          const SizedBox(height: LammaSpace.md),
          Text(
            title,
            style: LammaType.titleLg.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          if (body != null) ...[
            const SizedBox(height: LammaSpace.xs),
            Text(
              body!,
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: LammaSpace.lg),
            LammaButton(
              label: actionLabel!,
              icon: actionIcon == null ? null : Icon(actionIcon),
              kind: LammaButtonKind.secondary,
              size: LammaButtonSize.md,
              expand: false,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}
