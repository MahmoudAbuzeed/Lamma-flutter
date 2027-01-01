import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../occasions/presentation/occasion_look.dart';
import '../../../play/domain/answer_payload.dart';
import '../../../rooms/presentation/team_look.dart';
import '../../../share/presentation/share_result.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../../domain/team_play.dart';
import '../match_widgets.dart';
import '../party/party_format.dart' show revealText;
import '../party/party_parts.dart' show PartyQuestionCard;
import 'team_format.dart';
import 'team_question_view.dart' show TeamFace;

/// REVEAL: the right answer, then each side's answer with what its members
/// had suggested, so «Ahmed had it» can be seen.
class TeamRevealView extends ConsumerWidget {
  const TeamRevealView({required this.matchId, required this.direction, super.key});

  final String matchId;
  final TextDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final m = ref.watch(
      matchControllerProvider(matchId).select(
        (s) =>
            (item: s.item, reveal: s.reveal, play: s.teamPlay, team: s.myTeam, total: s.itemCount),
      ),
    );
    final play = m.play;
    if (play == null) return const SizedBox.shrink();
    final r = m.reveal;
    final item = m.item;
    // My side's answer first: it is the one I am waiting for.
    final sides = [...play.rows]
      ..sort((a, b) => a.team == m.team ? -1 : (b.team == m.team ? 1 : a.team.compareTo(b.team)));
    final optionId = r?.correct?.optionId;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        if (item != null)
          PartyQuestionCard(item: item, total: m.total, direction: direction, compact: true),
        const SizedBox(height: LammaSpace.md),
        if (r?.correct != null)
          StaggerIn(
            index: 0,
            child: RepaintBoundary(
              child: GlowCard(
                glow: GlowLevel.card,
                accent: c.correct,
                child: Row(
                  children: [
                    const LammaEmoji('🎯', size: LammaIconSize.xl),
                    const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: optionId != null
                          ? AnswerFace(
                              item: item,
                              payload: OptionAnswer(optionId).toJson(),
                              style: LammaType.displaySm.copyWith(color: c.correct),
                              maxLines: 3,
                            )
                          : EmojiText(
                              revealText(item, r),
                              style: LammaType.displaySm.copyWith(color: c.correct),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        for (final (i, side) in sides.indexed) ...[
          const SizedBox(height: LammaSpace.md),
          StaggerIn(
            index: i + 1,
            child: _SideReveal(matchId: matchId, side: side, reveal: r, item: item),
          ),
        ],
        if ((r?.explanation ?? '').isNotEmpty) ...[
          const SizedBox(height: LammaSpace.md),
          Text(r!.explanation!, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
        ],
      ],
    );
  }
}

class _SideReveal extends ConsumerWidget {
  const _SideReveal({
    required this.matchId,
    required this.side,
    required this.reveal,
    required this.item,
  });

  final String matchId;
  final TeamRow side;
  final MatchReveal? reveal;
  final MatchItem? item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final color = teamColor(context, side.team);
    final standings = ref.watch(matchControllerProvider(matchId).select((s) => s.standings));
    final row = reveal?.perTeam.where((p) => p.team == side.team).firstOrNull;
    final right = row?.isCorrect ?? false;
    final said = [
      for (final p in reveal?.perPlayer ?? const <PlayerReveal>[])
        if (side.members.contains(p.userId) && p.payload != null) p,
    ];
    Standing? who(String id) => standings.where((s) => s.userId == id).firstOrNull;
    return RepaintBoundary(
      child: GlowCard(
        borderSide: BorderSide(color: color, width: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    teamLabel(l10n, side.team, custom: side.name),
                    style: LammaType.titleMd.copyWith(color: color),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (row != null)
                  Text(
                    '+${row.points}',
                    style: LammaType.statLg.copyWith(color: right ? c.correct : c.textMuted),
                    textDirection: TextDirection.ltr,
                  ),
              ],
            ),
            const SizedBox(height: LammaSpace.xs),
            Row(
              children: [
                if (row?.payload != null) ...[
                  _Verdict(right: right, size: LammaIconSize.lg),
                  const SizedBox(width: LammaSpace.sm),
                ],
                Expanded(
                  child: AnswerFace(
                    item: item,
                    payload: row?.payload,
                    style: LammaType.titleLg.copyWith(color: c.textPrimary),
                  ),
                ),
              ],
            ),
            if (row?.auto ?? false) ...[
              const SizedBox(height: LammaSpace.xs),
              Text(l10n.teamAutoSent, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
            ],
            // Alone on a side, the suggestion is the answer above.
            if (side.members.length > 1 && said.isNotEmpty) ...[
              Divider(height: LammaSpace.xl, thickness: 1, color: c.hairline),
              for (final p in said)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: LammaSpace.xs),
                  child: Row(
                    children: [
                      TeamFace(player: who(p.userId), captain: p.userId == side.captainId),
                      const SizedBox(width: LammaSpace.sm),
                      Expanded(
                        child: Text(
                          who(p.userId)?.name ?? '',
                          style: LammaType.labelLg.copyWith(color: c.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      Flexible(
                        child: AnswerFace(
                          item: item,
                          payload: p.payload,
                          style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                          maxLines: 1,
                        ),
                      ),
                      const SizedBox(width: LammaSpace.sm),
                      _Verdict(right: p.isCorrect, size: LammaIconSize.md),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Verdict extends StatelessWidget {
  const _Verdict({required this.right, required this.size});

  final bool right;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Icon(
      right ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
      size: size,
      color: right ? c.correct : c.wrong,
    );
  }
}

/// The two sides on their cards: who is on each and, once play has begun, its score.
class TeamTable extends ConsumerWidget {
  const TeamTable({required this.matchId, super.key, this.scores = true});

  final String matchId;
  final bool scores;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          rows: s.teamPlay?.rows ?? const <TeamRow>[],
          standings: s.standings,
          team: s.myTeam,
          me: s.me,
        ),
      ),
    );
    final rows = [...v.rows];
    if (scores) rows.sort((a, b) => b.score.compareTo(a.score));
    Standing? who(String id) => v.standings.where((s) => s.userId == id).firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: LammaSpace.md),
          StaggerIn(
            index: i,
            child: GlowCard(
              borderSide: BorderSide(
                color: teamColor(context, r.team),
                width: r.team == v.team ? 2.5 : 1,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          teamLabel(l10n, r.team, custom: r.name),
                          style: LammaType.titleLg.copyWith(color: teamColor(context, r.team)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (scores)
                        CountUp(
                          value: r.score,
                          style: LammaType.displaySm.copyWith(color: c.textPrimary),
                          duration: Motion.slow,
                        ),
                    ],
                  ),
                  const SizedBox(height: LammaSpace.sm),
                  Wrap(
                    spacing: LammaSpace.md,
                    runSpacing: LammaSpace.sm,
                    children: [
                      for (final id in r.members)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TeamFace(player: who(id), captain: id == r.captainId, mine: id == v.me),
                            const SizedBox(width: LammaSpace.sm),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 110),
                              child: Text(
                                id == v.me ? l10n.teamYou : (who(id)?.name ?? ''),
                                style: LammaType.labelLg.copyWith(color: c.textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// PODIUM and after: the side that won or the draw, both scores, the awards.
class TeamWinnerView extends ConsumerWidget {
  const TeamWinnerView({required this.matchId, super.key, this.roomId});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          play: s.teamPlay,
          awards: s.podium?.awards ?? const <MatchAward>[],
          xp: s.me == null ? null : s.podium?.xp[s.me],
          recap: s.recap?['recap']?.toString() ?? '',
          standings: s.podium?.standings ?? s.standings,
        ),
      ),
    );
    final play = v.play;
    if (play == null) return const SizedBox.shrink();
    final winner = play.leader;
    final hue = winner == null ? PaneHue.slate : teamHue(winner);
    final pane = context.pane(hue);
    final names = {for (final p in v.standings) p.userId: p.name};
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        RoomOccasionBanner(roomId: roomId),
        GlassPane(
          hue: hue,
          hero: true,
          child: Column(
            children: [
              LammaEmoji(winner == null ? '🤝' : '🏆', size: 64),
              const SizedBox(height: LammaSpace.sm),
              Text(
                winner == null
                    ? l10n.teamDraw
                    : l10n.teamWins(teamLabel(l10n, winner, custom: play.row(winner)?.name)),
                style: LammaType.displayMd.copyWith(color: pane.on),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final team in teamSides) ...[
                    if (team > 0)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
                        child: Text(
                          ':',
                          style: LammaType.numberScore.copyWith(color: pane.onMuted),
                        ),
                      ),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${play.scoreOf(team)}',
                            style: LammaType.numberScore.copyWith(color: pane.on),
                            textDirection: TextDirection.ltr,
                          ),
                          Text(
                            teamLabel(l10n, team, custom: play.row(team)?.name),
                            style: LammaType.labelMd.copyWith(color: pane.onMuted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              if (v.xp != null) ...[
                const SizedBox(height: LammaSpace.md),
                StatChip(StatKind.xp, '+${v.xp}', color: pane.on),
              ],
            ],
          ),
        ),
        const SizedBox(height: LammaSpace.lg),
        ShareMatchButton(matchId: matchId, roomId: roomId),
        if (v.awards.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          GlowCard(
            padding: const EdgeInsets.symmetric(vertical: LammaSpace.xs),
            child: Column(
              children: [
                for (final a in v.awards)
                  MatchAwardRow(
                    award: a.name.isNotEmpty ? a : a.copyWith(name: names[a.userId] ?? ''),
                  ),
              ],
            ),
          ),
        ],
        if (v.recap.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          GlowCard(
            child: Text(v.recap, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
          ),
        ],
      ],
    );
  }
}
