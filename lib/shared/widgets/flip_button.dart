import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';

/// Small round "turn the card over" affordance that sits on a card corner. 32 pt hit target
/// around a 24 pt disc; the tooltip doubles as the semantics label.
class FlipButton extends StatelessWidget {
  const FlipButton({
    required this.tooltip,
    required this.onTap,
    super.key,
    this.icon = Icons.flip_rounded,
  });

  final String tooltip;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: Container(
              width: 24,
              height: 24,
              decoration: ShapeDecoration(
                color: c.surface,
                shape: CircleBorder(side: BorderSide(color: c.outline)),
              ),
              child: Icon(icon, size: 16, color: c.textSecondary),
            ),
          ),
        ),
      ),
    );
  }
}
