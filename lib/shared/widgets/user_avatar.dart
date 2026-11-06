import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Round avatar showing the first letter of [name].
class UserAvatar extends StatelessWidget {
  const UserAvatar({required this.name, super.key, this.size = 40, this.onTap, this.semanticLabel});

  final String name;
  final double size;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final trimmed = name.trim();
    final avatar = DecoratedBox(
      decoration: ShapeDecoration(
        shape: CircleBorder(side: BorderSide(color: c.outline)),
      ),
      position: DecorationPosition.foreground,
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: c.surfaceRaised,
        child: Text(
          trimmed.isEmpty ? '🙂' : trimmed.characters.first,
          style: (size >= 56 ? LammaType.displayMd : LammaType.titleLg).copyWith(
            color: c.saffronText,
          ),
        ),
      ),
    );
    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: semanticLabel ?? name,
      excludeSemantics: true,
      child: Squishy(onTap: onTap, child: avatar),
    );
  }
}
