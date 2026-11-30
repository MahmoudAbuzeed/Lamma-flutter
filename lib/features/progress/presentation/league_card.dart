import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../domain/progress.dart';
import 'badge_tile.dart';

String tierEmoji(String tier) => switch (tier) {
  'SILVER' => '🥈',
  'GOLD' => '🥇',
  'PLATINUM' => '💎',
  'DIAMOND' => '👑',
  _ => '🥉',
};

String tierName(L10n l10n, String tier) => switch (tier) {
  'SILVER' => l10n.tierSilver,
  'GOLD' => l10n.tierGold,
  'PLATINUM' => l10n.tierPlatinum,
  'DIAMOND' => l10n.tierDiamond,
  _ => l10n.tierBronze,
};

/// Where a rank sits in the weekly table: moving up, moving down, or staying.
enum LeagueZone {
  promote(LammaIcons.arrowUp),
  hold(LammaIcons.remove),
  demote(LammaIcons.arrowDown);

  const LeagueZone(this.icon);

  final IconData icon;

  static LeagueZone of(League league, int rank) => league.promotes(rank)
      ? LeagueZone.promote
      : league.demotes(rank)
      ? LeagueZone.demote
      : LeagueZone.hold;

  Color color(LammaColors c) => switch (this) {
    LeagueZone.promote => c.correct,
    LeagueZone.demote => c.wrong,
    LeagueZone.hold => c.textMuted,
  };
}

/// The tier's art in a medallion ringed with the tier's metal.
class TierEmblem extends StatelessWidget {
  const TierEmblem({required this.tier, super.key, this.size = 56});

  final String tier;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = LammaColors.tier(tier);
    return Medallion(
      emoji: tierEmoji(tier),
      size: size,
      ring: tier == 'DIAMOND'
          ? [...LammaColors.diamondPrism, LammaColors.diamondPrism.first]
          : [p.hi, p.base, p.lo, p.hi],
      tint: p.base,
    );
  }
}

class LeagueCard extends StatelessWidget {
  const LeagueCard({required this.status, super.key, this.onTap});

  final LeagueStatus? status;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final league = status?.league;
    final tier = league?.tier ?? 'BRONZE';
    final rank = league?.myRank;
    final zone = league == null || rank == null ? null : LeagueZone.of(league, rank);
    return GlowCard(
      onTap: onTap,
      child: Row(
        children: [
          TierEmblem(tier: tier),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${l10n.league} · ${tierName(l10n, tier)}',
                  style: LammaType.labelLg.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: LammaSpace.xs),
                if (status?.enabled == false)
                  Text(l10n.leagueOffShort, style: LammaType.titleMd.copyWith(color: c.textMuted))
                else if (league == null)
                  Text('—', style: LammaType.statLg.copyWith(color: c.textPrimary))
                else
                  Row(
                    children: [
                      Text(
                        '#${rank ?? '-'} / ${league.size}',
                        style: LammaType.statLg.copyWith(color: c.textPrimary),
                        textDirection: TextDirection.ltr,
                      ),
                      if (zone != null) ...[
                        const SizedBox(width: LammaSpace.sm),
                        Icon(zone.icon, size: LammaIconSize.sm, color: zone.color(c)),
                      ],
                    ],
                  ),
                if (league != null) ...[
                  const SizedBox(height: LammaSpace.xs),
                  Row(
                    children: [
                      Icon(LammaIcons.clock, size: LammaIconSize.xs, color: c.textMuted),
                      const SizedBox(width: LammaSpace.xs),
                      Countdown(
                        until: league.finalizesAt,
                        style: LammaType.statSm.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onTap != null)
            Icon(LammaIcons.chevronEnd, size: LammaIconSize.sm, color: c.textMuted),
        ],
      ),
    );
  }
}
