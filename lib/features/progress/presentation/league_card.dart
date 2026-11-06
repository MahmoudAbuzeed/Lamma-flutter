import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/widgets/widgets.dart';
import '../../home/presentation/widgets/home_widgets.dart';
import '../domain/progress.dart';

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

/// Tier emblem on a gradient.
class TierEmblem extends StatelessWidget {
  const TierEmblem({required this.tier, super.key, this.size = 56});

  final String tier;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = LammaColors.tier(tier);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: tier == 'DIAMOND'
            ? const SweepGradient(colors: [...LammaColors.diamondPrism, Color(0xFF8EC5FF)])
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.hi, p.base, p.lo],
              ),
        boxShadow: [BoxShadow(color: p.base.withValues(alpha: 0.5), blurRadius: 16)],
      ),
      alignment: Alignment.center,
      child: Text(tierEmoji(tier), style: TextStyle(fontSize: size * 0.5)),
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
    final p = LammaColors.tier(tier);
    final rank = league?.myRank;
    final zone = league == null || rank == null
        ? null
        : league.promotes(rank)
        ? ('⬆️', c.correct)
        : league.demotes(rank)
        ? ('⬇️', c.wrong)
        : ('➖', c.textMuted);
    return GlowCard(
      glow: GlowLevel.soft,
      accent: p.base,
      onTap: onTap,
      child: Row(
        children: [
          TierEmblem(tier: tier),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🏆 ${l10n.league} · ${tierName(l10n, tier)}',
                  style: LammaType.labelLg.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: 4),
                if (status?.enabled == false)
                  Text(l10n.comingSoon, style: LammaType.titleMd.copyWith(color: c.textMuted))
                else if (league == null)
                  Text('—', style: LammaType.displaySm.copyWith(color: c.textPrimary))
                else
                  Row(
                    children: [
                      Text(
                        '#${rank ?? '-'} / ${league.size}',
                        style: LammaType.displaySm.copyWith(color: c.textPrimary),
                        textDirection: TextDirection.ltr,
                      ),
                      const SizedBox(width: 8),
                      if (zone != null)
                        Text(zone.$1, style: TextStyle(fontSize: 16, color: zone.$2)),
                    ],
                  ),
                if (league != null)
                  Row(
                    children: [
                      Icon(Icons.schedule_rounded, size: 14, color: c.textMuted),
                      const SizedBox(width: 4),
                      Countdown(
                        until: league.finalizesAt,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: c.textMuted),
        ],
      ),
    );
  }
}
