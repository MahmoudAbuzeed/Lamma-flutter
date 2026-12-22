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

/// A [StatChip] for a count that changes under the player's eyes (the coins and the streak in
/// Home's header): the number rolls to its new value, and the chip pops when it went up.
/// Nothing moves on the first build.
class RollingStatChip extends StatefulWidget {
  const RollingStatChip(
    this.kind,
    this.count, {
    super.key,
    this.format,
    this.pill = false,
    this.color,
    this.onTap,
    this.semanticLabel,
    this.trailing,
  });

  final StatKind kind;
  final int count;

  /// How a count is written ("12.3K"); plain digits when null.
  final String Function(int count)? format;
  final bool pill;
  final Color? color;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final Widget? trailing;

  @override
  State<RollingStatChip> createState() => _RollingStatChipState();
}

class _RollingStatChipState extends State<RollingStatChip> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: Motion.bouncy,
    value: 1,
  );

  /// Small enough that two chips side by side can pop together without touching.
  static const double _peak = 1.07;

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween<double>(begin: 1, end: _peak).chain(CurveTween(curve: Motion.standard)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween<double>(begin: _peak, end: 1).chain(CurveTween(curve: Motion.back)),
      weight: 65,
    ),
  ]).animate(_pop);

  @override
  void didUpdateWidget(RollingStatChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.count > oldWidget.count && context.motion.decor) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final write = widget.format ?? (int n) => '$n';
    return ScaleTransition(
      scale: _scale,
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: widget.count.toDouble()),
        duration: context.motion.structure ? Motion.celebrate : Duration.zero,
        curve: Motion.expo,
        builder: (context, value, _) => StatChip(
          widget.kind,
          write(value.round()),
          pill: widget.pill,
          color: widget.color,
          onTap: widget.onTap,
          semanticLabel: widget.semanticLabel,
          trailing: widget.trailing,
        ),
      ),
    );
  }
}
