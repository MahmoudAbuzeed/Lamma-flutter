import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import 'party_format.dart';
import 'party_parts.dart';
import 'party_scores_view.dart';

/// Chip shown on the finale question: its difficulty and the bet riding on it.
class FinaleBadge extends StatelessWidget {
  const FinaleBadge({required this.difficulty, super.key, this.bet});

  final String? difficulty;
  final int? bet;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final tone = c.difficulty(difficulty);
    return GlowCard(
      glow: GlowLevel.soft,
      accent: tone,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          Icon(LammaIcons.trophy, color: tone),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Text(
              '${l10n.finaleTitle} · ${difficultyLabel(l10n, difficulty)}',
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
            ),
          ),
          if (bet != null)
            Text(
              '±$bet',
              style: LammaType.statMd.copyWith(color: c.coinText),
              textDirection: TextDirection.ltr,
            ),
        ],
      ),
    );
  }
}

/// FINALE_VOTE: everyone chooses how hard the last question should be. Each
/// option shows who is on it.
class PartyVoteView extends ConsumerWidget {
  const PartyVoteView({required this.matchId, super.key});

  static const options = ['EASY', 'MEDIUM', 'HARD'];

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final provider = matchControllerProvider(matchId);
    final v = ref.watch(
      provider.select(
        (s) => (
          finale: s.finale ?? const FinaleState(),
          mine: s.myVote,
          canVote: !s.isReferee && !s.spectating,
          standings: s.standings,
        ),
      ),
    );
    final f = v.finale;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        GlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.finaleVotePrompt,
                style: LammaType.displaySm.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.lg),
              for (final k in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: LammaSpace.md),
                  child: _VoteOption(
                    key: ValueKey('vote-$k'),
                    label: difficultyLabel(l10n, k),
                    tone: c.difficulty(k),
                    selected: v.mine == k,
                    count: f.count(k),
                    voters: [
                      for (final s in v.standings)
                        if (f.votes[s.userId] == k) s,
                    ],
                    onTap: v.canVote
                        ? () {
                            ref.read(hapticsProvider).tap();
                            ref.read(provider.notifier).vote(k);
                          }
                        : null,
                  ),
                ),
              Text(
                l10n.votesCount(f.voted, f.total),
                style: LammaType.labelLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VoteOption extends StatelessWidget {
  const _VoteOption({
    required this.label,
    required this.tone,
    required this.selected,
    required this.count,
    required this.voters,
    required this.onTap,
    super.key,
  });

  static const int _faces = 4;

  final String label;
  final Color tone;
  final bool selected;
  final int count;

  /// Known voters; empty when the match only sends a tally.
  final List<Standing> voters;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final shown = voters.take(_faces).toList();
    final more = (voters.isEmpty ? count : voters.length) - shown.length;
    return Squishy(
      enabled: onTap != null,
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.sm),
        decoration: ShapeDecoration(
          color: selected ? tone.withValues(alpha: tone.a * 0.16) : c.surface,
          shape: LammaShape.squircle(
            LammaRadius.md,
            side: BorderSide(color: selected ? tone : c.outline, width: selected ? 2 : 1),
          ),
        ),
        child: Row(
          children: [
            Icon(selected ? LammaIcons.radioOn : LammaIcons.radioOff, color: tone),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Text(label, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
            ),
            for (final s in shown)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: LammaSpace.xs),
                child: UserAvatar(userId: s.userId, name: s.name, imageUrl: s.avatarUrl, size: 28),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: LammaSpace.sm),
                child: Text(
                  voters.isEmpty ? '$more' : '+$more',
                  style: LammaType.statMd.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// FINALE_WAGER before the bets are shown: three stakes on the lit pane, the
/// player's score beside them, and the scores below.
class PartyStakeView extends ConsumerStatefulWidget {
  const PartyStakeView({required this.matchId, super.key});

  final String matchId;

  @override
  ConsumerState<PartyStakeView> createState() => _PartyStakeViewState();
}

class _PartyStakeViewState extends ConsumerState<PartyStakeView> {
  int? _chosen;
  bool _sending = false;

  Future<void> _lock() async {
    final stake = _chosen;
    if (stake == null || _sending) return;
    setState(() => _sending = true);
    await ref.read(matchControllerProvider(widget.matchId).notifier).finaleWager(stake);
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pane = context.pane(PaneHue.night);
    final v = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (
          level: s.finale?.difficulty,
          stakes: s.finaleStakes,
          score: s.myScore,
          bet: s.finaleBet,
          plays: !s.isReferee && !s.spectating,
          wagered: s.finale?.wagered ?? 0,
          total: s.finale?.total ?? 0,
          table: s.isTable,
        ),
      ),
    );
    final locked = v.bet != null;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        GlassPane(
          hue: PaneHue.night,
          hero: true,
          radius: LammaRadius.xl,
          glowAt: Alignment.topCenter,
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              children: [
                Text(
                  l10n.levelQuestion(difficultyLabel(l10n, v.level)),
                  style: LammaType.displaySm.copyWith(color: pane.on),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: LammaSpace.xs),
                Text(
                  v.plays ? l10n.finaleWagerUpTo(v.stakes.last) : l10n.playersBetting,
                  style: LammaType.bodyMd.copyWith(color: pane.onMuted),
                  textAlign: TextAlign.center,
                ),
                if (v.plays)
                  Text(
                    l10n.finaleSilenceLoses,
                    style: LammaType.bodySm.copyWith(color: pane.onMuted),
                    textAlign: TextAlign.center,
                  ),
                if (v.plays) ...[
                  const SizedBox(height: LammaSpace.lg),
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        for (final stake in v.stakes)
                          _Stake(
                            key: ValueKey('stake-$stake'),
                            value: stake,
                            selected: (locked ? v.bet : _chosen) == stake,
                            pane: pane,
                            onTap: locked || _sending
                                ? null
                                : () {
                                    ref.read(hapticsProvider).tap();
                                    setState(() => _chosen = stake);
                                  },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: LammaSpace.lg),
                  Text(
                    l10n.currentScore(ScorePill.inText(v.score)),
                    style: LammaType.titleMd.copyWith(color: pane.on),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: LammaSpace.lg),
                  if (locked)
                    PopIn(
                      child: Text(
                        l10n.betLocked(v.bet!),
                        style: LammaType.titleLg.copyWith(color: pane.glow),
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    LammaButton(
                      label: l10n.lockBet,
                      icon: const Icon(LammaIcons.lock),
                      kind: LammaButtonKind.accent,
                      size: LammaButtonSize.md,
                      loading: _sending,
                      onPressed: _chosen == null || _sending ? null : _lock,
                    ),
                ],
                if (v.table && v.total > 0) ...[
                  const SizedBox(height: LammaSpace.md),
                  Text(
                    l10n.betsCount(v.wagered, v.total),
                    style: LammaType.labelLg.copyWith(color: pane.onMuted),
                    textAlign: TextAlign.center,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: LammaSpace.md),
        PartyScoresCard(matchId: widget.matchId, deltas: false),
      ],
    );
  }
}

class _Stake extends StatelessWidget {
  const _Stake({
    required this.value,
    required this.selected,
    required this.pane,
    required this.onTap,
    super.key,
  });

  final int value;
  final bool selected;
  final PanePalette pane;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Squishy(
      enabled: onTap != null,
      onTap: onTap,
      semanticLabel: '$value',
      child: Container(
        width: 68,
        height: 68,
        alignment: Alignment.center,
        decoration: ShapeDecoration(
          color: selected ? c.coin : pane.onFaint,
          shape: CircleBorder(
            side: BorderSide(color: selected ? c.coinShine : pane.onMuted, width: 2),
          ),
        ),
        child: Text(
          '$value',
          style: LammaType.statLg.copyWith(color: selected ? LammaPanes.ink : pane.on),
          textDirection: TextDirection.ltr,
        ),
      ),
    );
  }
}

/// FINALE_WAGER once the bets are on the table: every player's bet beside
/// their score, until the host opens the last question.
class PartyStakesView extends ConsumerWidget {
  const PartyStakesView({required this.matchId, super.key});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          finale: s.finale ?? const FinaleState(),
          standings: s.standings,
          me: s.me,
          host: s.hostUserId,
        ),
      ),
    );
    final rows = v.finale.wagers ?? const <FinaleWager>[];
    Standing? of(String id) {
      for (final s in v.standings) {
        if (s.userId == id) return s;
      }
      return null;
    }

    Widget caption(String text) => SizedBox(
      width: 64,
      child: Text(
        text,
        style: LammaType.labelMd.copyWith(color: c.textSecondary),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        PartyCard(
          title: l10n.finalStakes,
          trailing: CountChip('${v.finale.wagered}/${v.finale.total}'),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg),
              child: Row(
                children: [const Spacer(), caption(l10n.stakeColumn), caption(l10n.scoreColumn)],
              ),
            ),
            for (final (i, w) in rows.indexed)
              StaggerIn(
                index: i,
                child: PartyRow(
                  mine: w.userId == v.me,
                  children: [
                    PlayerFace(
                      userId: w.userId,
                      name: of(w.userId)?.name ?? '',
                      avatarUrl: of(w.userId)?.avatarUrl,
                      host: w.userId == v.host,
                    ),
                    const SizedBox(width: LammaSpace.md),
                    Expanded(
                      child: Text(
                        of(w.userId)?.name ?? '',
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Text(
                        '${w.wager}',
                        style: LammaType.statLg.copyWith(color: c.coinText),
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                    SizedBox(
                      width: 56,
                      child: Center(child: ScorePill(score: w.score)),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
