import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/media/media_url.dart';
import '../../core/theme/theme.dart';
import '../decor/avatar_frame.dart';
import '../decor/decor_scope.dart';
import '../motion/motion.dart';

/// Round avatar: the user's picture when there is one, else the first letter of [name].
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    required this.name,
    super.key,
    this.imageUrl,
    this.image,
    this.size = 40,
    this.userId,
    this.frame,
    this.onTap,
    this.semanticLabel,
  });

  final String name;
  final String? imageUrl;

  /// A picture already in memory (one just chosen); shown instead of [imageUrl].
  final ImageProvider? image;
  final double size;

  /// Whose picture it is: in a room it wears the frame that player has on ([DecorScope]).
  final String? userId;

  /// A frame to draw whoever it is.
  final AvatarFrame? frame;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final trimmed = name.trim();
    final url = resolveMediaUrl(imageUrl);
    final picture = image ?? (url == null ? null : CachedNetworkImageProvider(url));
    final worn = frame ?? (userId == null ? null : DecorScope.of(context)?.frames[userId]);
    final plain = DecoratedBox(
      decoration: ShapeDecoration(
        shape: CircleBorder(side: BorderSide(color: c.hairline)),
      ),
      position: DecorationPosition.foreground,
      child: CircleAvatar(
        radius: size / 2,
        backgroundColor: c.surfaceRaised,
        foregroundImage: picture,
        // A picture that will not load (deleted, offline) leaves the letter showing.
        onForegroundImageError: picture == null ? null : (_, _) {},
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
    final avatar = FramedAvatar(frame: worn, size: size, child: plain);
    if (onTap == null) return avatar;
    return Semantics(
      button: true,
      label: semanticLabel ?? name,
      excludeSemantics: true,
      child: Squishy(onTap: onTap, child: avatar),
    );
  }
}
