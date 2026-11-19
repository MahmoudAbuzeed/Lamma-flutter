import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import 'glow_card.dart';

/// A titled card holding rows separated by hairlines. Renders nothing when
/// every row was filtered out by flags.
class RowGroup extends StatelessWidget {
  const RowGroup({required this.children, super.key, this.title});

  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (children.isEmpty) return const SizedBox.shrink();
    final c = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: LammaSpace.xs, bottom: LammaSpace.sm),
            child: Text(title!, style: LammaType.labelLg.copyWith(color: c.textSecondary)),
          ),
        GlowCard(
          padding: EdgeInsets.zero,
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: LammaShape.card()),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (final (i, row) in children.indexed) ...[
                    if (i > 0) Divider(height: 1, thickness: 1, indent: 64, color: c.hairline),
                    row,
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
