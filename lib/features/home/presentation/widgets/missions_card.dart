import 'package:flutter/material.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../progress/domain/progress.dart';

String _progressText(Mission m) => '${m.done ? m.target : m.progress.toInt()} / ${m.target}';

/// Today's missions as one card: every mission visible at once, each with its progress and
/// what it pays. Tapping one explains it and offers a way to play.
class MissionsCard extends StatelessWidget {
  const MissionsCard({required this.missions, required this.onPlay, super.key});

  final List<Mission> missions;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (missions.isEmpty) return const SizedBox.shrink();
    final done = missions.where((m) => m.done).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: l10n.missions,
          trailing: Text(
            l10n.countOf(done, missions.length),
            style: LammaType.statMd.copyWith(
              color: done == missions.length ? c.correct : c.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
          child: GlowCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, mission) in missions.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: c.hairline,
                      indent: LammaSpace.lg,
                      endIndent: LammaSpace.lg,
                    ),
                  MissionRow(
                    mission: mission,
                    onTap: () => showMissionSheet(context, mission, onPlay: onPlay),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class MissionRow extends StatelessWidget {
  const MissionRow({required this.mission, super.key, this.onTap});

  final Mission mission;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = mission.done;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: done ? c.correctSoft : c.surfaceGlass,
                shape: LammaShape.squircle(LammaRadius.sm),
              ),
              child: LammaEmoji(mission.emoji, size: 28),
            ),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mission.title,
                    style: LammaType.labelLg.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: LammaSpace.sm - 2),
                  Row(
                    children: [
                      Expanded(
                        child: LammaProgressBar(
                          value: mission.fraction,
                          height: 6,
                          color: done ? c.correct : c.saffron,
                        ),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Text(
                        _progressText(mission),
                        textDirection: TextDirection.ltr,
                        style: LammaType.statSm.copyWith(color: c.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: LammaSpace.md),
            if (done)
              Icon(LammaIcons.checkCircle, size: LammaIconSize.lg, color: c.correct)
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatChip(StatKind.xp, '+${mission.rewardXp}', small: true),
                  const SizedBox(height: LammaSpace.xs),
                  StatChip(StatKind.coins, '+${mission.rewardCoins}', small: true),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showMissionSheet(
  BuildContext context,
  Mission mission, {
  required VoidCallback onPlay,
}) {
  final c = context.colors;
  final l10n = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.xl,
          LammaSpace.sm,
          LammaSpace.xl,
          LammaSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                LammaEmoji(mission.emoji, size: 44),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    mission.title,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  ),
                ),
                if (mission.done) Icon(LammaIcons.checkCircle, color: c.correct),
              ],
            ),
            const SizedBox(height: LammaSpace.lg),
            LammaProgressBar(value: mission.fraction, color: mission.done ? c.correct : c.saffron),
            const SizedBox(height: LammaSpace.sm),
            Row(
              children: [
                Text(
                  _progressText(mission),
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
                const Spacer(),
                StatChip(StatKind.xp, '+${mission.rewardXp}'),
                const SizedBox(width: LammaSpace.md),
                StatChip(StatKind.coins, '+${mission.rewardCoins}'),
              ],
            ),
            if (!mission.done) ...[
              const SizedBox(height: LammaSpace.xl),
              LammaButton(
                label: l10n.playCta,
                icon: const Icon(LammaIcons.play),
                onPressed: () {
                  Navigator.of(sheet).pop();
                  onPlay();
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
