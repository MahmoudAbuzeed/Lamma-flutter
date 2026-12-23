import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../progress/domain/progress.dart';

/// Thousands shortened so a balance never crowds the greeting out of the header.
String compactCount(int n) {
  if (n < 10000) return '$n';
  if (n < 100000) return '${(n / 1000).toStringAsFixed(1)}K';
  if (n < 1000000) return '${n ~/ 1000}K';
  return '${(n / 1000000).toStringAsFixed(1)}M';
}

/// Top of Home: who is playing (avatar in its level ring, greeting, how far the next level
/// is) and what they hold (streak, coins). The counts roll when a play changed them.
class HomeHeader extends StatelessWidget {
  const HomeHeader({
    required this.name,
    required this.greeting,
    super.key,
    this.avatarUrl,
    this.progress,
    this.onProfile,
  });

  /// Empty for a guest: the avatar shows an icon.
  final String name;
  final String greeting;
  final String? avatarUrl;
  final Progress? progress;
  final VoidCallback? onProfile;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final p = progress;
    final toNext = p == null ? 0 : (p.xpForNextLevel - p.xpIntoLevel).clamp(0, p.xpForNextLevel);
    final streak = p?.streak;
    final count = streak?.currentStreak ?? 0;
    final lit = (streak?.playedToday ?? false) || count > 0;
    final atRisk = streak?.atRisk ?? false;
    final freezes = (streak?.freezesAvailable ?? 0).clamp(0, 2);
    final avatar = UserAvatar(
      name: name,
      imageUrl: avatarUrl,
      size: 44,
      semanticLabel: l10n.tabMe,
      onTap: onProfile,
    );
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.lg,
        ),
        child: Row(
          children: [
            if (p != null && p.hasLevel)
              LevelRing(level: p.level, progress: p.levelFraction, child: avatar)
            else
              avatar,
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    greeting,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // The ring carries the level's number; this is the way left to the next one,
                  // short enough to stay whole beside two chips on a narrow phone.
                  if (p != null && p.hasLevel)
                    Text(
                      l10n.xpToGo(toNext),
                      semanticsLabel: l10n.xpToNext(toNext),
                      style: LammaType.labelMd.copyWith(color: c.textSecondary),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            RollingStatChip(
              lit ? StatKind.streak : StatKind.streakOut,
              count,
              pill: true,
              color: atRisk ? c.timerWarn : (lit ? null : c.textSecondary),
              semanticLabel: '${l10n.streak} $count',
              onTap: onProfile,
              trailing: freezes == 0
                  ? null
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (var i = 0; i < freezes; i++)
                          const LammaEmoji('❄', size: LammaIconSize.xs),
                      ],
                    ),
            ),
            if (p != null) ...[
              const SizedBox(width: LammaSpace.sm),
              RollingStatChip(
                StatKind.coins,
                p.coins,
                format: compactCount,
                pill: true,
                semanticLabel: '${l10n.coins} ${p.coins}',
                onTap: onProfile,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
