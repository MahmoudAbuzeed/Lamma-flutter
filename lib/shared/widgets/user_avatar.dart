import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Round avatar: the user's picture when [imageUrl] is set, else the first letter of [name].
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    required this.name,
    super.key,
    this.imageUrl,
    this.size = 40,
    this.onTap,
    this.semanticLabel,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final trimmed = name.trim();
    final url = imageUrl;
    final avatar = DecoratedBox(
      decoration: ShapeDecoration(
        shape: CircleBorder(side: BorderSide(color: c.hairline)),
      ),
      position: DecorationPosition.foreground,
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: c.surfaceRaised,
        foregroundImage: url == null || url.isEmpty ? null : CachedNetworkImageProvider(url),
        child: trimmed.isEmpty
            ? Icon(LammaIcons.user, size: size * 0.5, color: c.saffronText)
            : Text(
                trimmed.characters.first,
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
