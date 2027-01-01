import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../occasions/presentation/occasion_look.dart';
import '../../../share/presentation/share_result.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../match_widgets.dart';
import 'party_format.dart';
import 'party_scores_view.dart';

/// PODIUM and after: who won, on the lit pane, then the final scores with
/// what the last question moved. Everyone level on the top score has won.
class PartyWinnerView extends ConsumerWidget {
  const PartyWinnerView({required this.matchId, super.key, this.roomId});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          standings: s.podium?.standings ?? s.standings,
          podium: s.podium,
          recap: s.recap,
          me: s.me,
        ),
      ),
    );
    final order = ranked(v.standings);
    final winners = order.where((s) => placeOf(order, s) == 1).toList();
    final iWon = winners.any((s) => s.userId == v.me);
    final Standing? face = iWon ? winners.firstWhere((s) => s.userId == v.me) : winners.firstOrNull;
    final awards = v.podium?.awards ?? const <MatchAward>[];
    final xp = v.me == null ? null : v.podium?.xp[v.me];
    final recap = v.recap?['recap']?.toString() ?? '';
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        RoomOccasionBanner(roomId: roomId),
        if (face != null)
          _WinnerPane(
            title: iWon ? l10n.youWon : l10n.playerWon(face.name),
            cheer: iWon ? l10n.congrats : null,
            winner: face,
            // Under someone else's face it would read as theirs.
            xp: iWon ? xp : null,
          ),
        if (!iWon && xp != null) ...[
          const SizedBox(height: LammaSpace.md),
          Center(
            child: DecoratedBox(
              decoration: ShapeDecoration(color: c.surfaceRaised, shape: const StadiumBorder()),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.md,
                  vertical: LammaSpace.xs + 2,
                ),
                child: StatChip(StatKind.xp, '+$xp'),
              ),
            ),
          ),
        ],
        const SizedBox(height: LammaSpace.md),
        ShareMatchButton(matchId: matchId, roomId: roomId),
        const SizedBox(height: LammaSpace.md),
        PartyScoresCard(matchId: matchId),
        if (awards.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.md),
          GlowCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, a) in awards.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: c.hairline,
                      indent: LammaSpace.lg,
                      endIndent: LammaSpace.lg,
                    ),
                  MatchAwardRow(award: a),
                ],
              ],
            ),
          ),
        ],
        if (recap.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.md),
          GlowCard(
            child: Text(recap, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
          ),
        ],
      ],
    );
  }
}

class _WinnerPane extends StatelessWidget {
  const _WinnerPane({
    required this.title,
    required this.cheer,
    required this.winner,
    required this.xp,
  });

  static const PaneHue _hue = PaneHue.night;
  static const double _face = 112;

  final String title;
  final String? cheer;
  final Standing winner;
  final int? xp;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      glowAt: const Alignment(0, -0.2),
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.xl),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          children: [
            PopIn(
              child: Text(
                title,
                style: LammaType.displayLg.copyWith(color: pane.on),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: LammaSpace.xl),
            PopIn(
              delay: const Duration(milliseconds: 200),
              child: SizedBox(
                width: _face + 40,
                height: _face + 28,
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: ShapeDecoration(color: pane.on, shape: const CircleBorder()),
                      child: UserAvatar(
                        userId: winner.userId,
                        name: winner.name,
                        imageUrl: winner.avatarUrl,
                        size: _face,
                      ),
                    ),
                    const PositionedDirectional(top: -6, end: 0, child: LammaEmoji('👑', size: 56)),
                    const PositionedDirectional(
                      bottom: -8,
                      start: 0,
                      child: LammaEmoji('🥇', size: 52),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: LammaSpace.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (cheer != null) ...[
                  const Mascot(size: 44, mood: MascotMood.celebrate),
                  const SizedBox(width: LammaSpace.sm),
                  Flexible(
                    child: Text(
                      cheer!,
                      style: LammaType.displayMd.copyWith(color: pane.glow),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            if (xp != null) ...[
              const SizedBox(height: LammaSpace.md),
              DecoratedBox(
                decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LammaSpace.md,
                    vertical: LammaSpace.xs + 2,
                  ),
                  child: StatChip(StatKind.xp, '+$xp', color: pane.on),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
