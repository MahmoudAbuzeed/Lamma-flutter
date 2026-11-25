import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';
import 'lamma_emoji.dart';

/// What a [StatChip] counts; each kind brings its picture and its text colour.
enum StatKind {
  xp('✨'),
  coins('🪙'),
  streak('🐈'),
  streakOut('🕯'),
  freeze('❄'),
  trophy('🏆'),
  star('⭐');

  const StatKind(this.emoji);

  final String emoji;
}

/// A count beside its picture: a streak, a coin balance, a reward. Plain by default (art and
/// number on whatever is behind it); [pill] gives it a paper capsule for use in a header.
class StatChip extends StatelessWidget {
  const StatChip(
    this.kind,
    this.text, {
    super.key,
    this.pill = false,
    this.small = false,
    this.color,
    this.onTap,
    this.semanticLabel,
    this.trailing,
  });

  final StatKind kind;

  /// Already formatted ("12", "+30", "4/6"); always laid out left to right.
  final String text;
  final bool pill;
  final bool small;

  /// Overrides the kind's colour, for chips drawn on a glass pane.
  final Color? color;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final tint =
        color ??
        switch (kind) {
          StatKind.xp => c.xp,
          StatKind.coins => c.coinText,
          StatKind.streak => c.flameText,
          _ => c.textPrimary,
        };
    final art = small ? LammaIconSize.sm : LammaIconSize.md;
    Widget chip = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LammaEmoji(kind.emoji, size: pill ? LammaIconSize.md + 2 : art),
        SizedBox(width: small ? 3 : LammaSpace.xs),
        Text(
          text,
          textDirection: TextDirection.ltr,
          maxLines: 1,
          style: (small ? LammaType.statSm : LammaType.statMd).copyWith(color: tint),
        ),
        if (trailing != null) ...[const SizedBox(width: LammaSpace.xs), trailing!],
      ],
    );
    if (pill) {
      chip = DecoratedBox(
        decoration: ShapeDecoration(
          color: c.surface,
          shape: StadiumBorder(side: BorderSide(color: c.hairline)),
          shadows: LammaGlow.paper(context),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(LammaSpace.sm, 6, LammaSpace.md, 6),
          child: chip,
        ),
      );
    }
    if (semanticLabel != null) {
      chip = Semantics(label: semanticLabel, excludeSemantics: true, child: chip);
    }
    if (onTap == null) return chip;
    return Squishy(onTap: onTap, child: chip);
  }
}
