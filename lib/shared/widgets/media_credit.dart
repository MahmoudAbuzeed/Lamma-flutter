import 'package:flutter/material.dart';

import '../../core/errors/error_presenter.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/theme.dart';

/// The credit a picture's licence asks for, as a small chip over its corner.
/// Tapping it shows the whole line. Nothing is drawn when [credit] is empty.
class MediaCredit extends StatelessWidget {
  const MediaCredit({required this.credit, super.key});

  final String? credit;

  @override
  Widget build(BuildContext context) {
    final text = credit?.trim() ?? '';
    if (text.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Semantics(
      button: true,
      label: context.l10n.pictureCredit(text),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => showToast(context, text),
        child: Container(
          constraints: const BoxConstraints(minHeight: 28, minWidth: 28, maxWidth: 180),
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 4),
          decoration: ShapeDecoration(
            color: c.surface.withValues(alpha: 0.85),
            shape: const StadiumBorder(),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LammaIcons.camera, size: 12, color: c.textSecondary),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  text,
                  // A credit keeps its own script's direction (most are names in Latin).
                  textDirection: RegExp('[\u0600-\u06FF]').hasMatch(text)
                      ? TextDirection.rtl
                      : TextDirection.ltr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: LammaType.labelSm.copyWith(color: c.textSecondary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [child] with its picture credit in the bottom corner.
class WithMediaCredit extends StatelessWidget {
  const WithMediaCredit({required this.credit, required this.child, super.key, this.fill = false});

  final String? credit;
  final Widget child;

  /// [child] fills the space it is given (a picture panel), instead of keeping its own size.
  final bool fill;

  @override
  Widget build(BuildContext context) {
    if (credit == null || credit!.trim().isEmpty) return child;
    return Stack(
      fit: fill ? StackFit.expand : StackFit.loose,
      children: [
        child,
        PositionedDirectional(
          end: LammaSpace.xs,
          bottom: LammaSpace.xs,
          child: MediaCredit(credit: credit),
        ),
      ],
    );
  }
}
