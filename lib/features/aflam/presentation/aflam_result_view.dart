import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/match_models.dart';
import '../domain/aflam_models.dart';
import 'aflam_format.dart';
import 'aflam_match_view.dart';

String _outcomeEmoji(String? outcome) => switch (outcome) {
  'guessed' => '✅',
  'passed' => '✋',
  'forfeit' => '🚩',
  _ => '⏳',
};

/// AFLAM_RESULT: the title, at last for everyone, how the turn ended, and
/// the host's way to put a wrongly counted turn right.
class AflamResultView extends ConsumerStatefulWidget {
  const AflamResultView({required this.matchId, required this.roomId, super.key});

  final String matchId;
  final String? roomId;

  @override
  ConsumerState<AflamResultView> createState() => _AflamResultViewState();
}

class _AflamResultViewState extends ConsumerState<AflamResultView> {
  bool _busy = false;

  Future<void> _override({required bool guessed}) async {
    if (_busy) return;
    setState(() => _busy = true);
    await ref
        .read(matchControllerProvider(widget.matchId).notifier)
        .aflamOverride(guessed: guessed);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (
          result: s.aflam?.result,
          team: s.aflam?.team,
          guesser: s.standingOf(s.aflam?.result?.guessedBy ?? '')?.name,
          picker: s.standingOf(s.aflam?.result?.pickedBy ?? '')?.name,
          isHost: s.isHost,
        ),
      ),
    );
    final r = v.result;
    if (r == null) return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
    final title = r.title;
    final team = v.team;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PopIn(child: Center(child: LammaEmoji(_outcomeEmoji(r.outcome), size: 64))),
            const SizedBox(height: LammaSpace.sm),
            Text(
              aflamOutcomeLabel(l10n, r.outcome),
              style: LammaType.displayMd.copyWith(color: r.guessed ? c.correct : c.textPrimary),
              textAlign: TextAlign.center,
            ),
            if (r.guessed && team != null) ...[
              const SizedBox(height: LammaSpace.xs),
              Text(
                [
                  aflamTeamLabel(context, ref, widget.roomId, team),
                  if (v.guesser != null && v.guesser!.isNotEmpty) l10n.aflamGuessedBy(v.guesser!),
                ].join(' · '),
                style: LammaType.titleMd.copyWith(color: aflamTeamColor(context, team)),
                textAlign: TextAlign.center,
              ),
            ],
            if (title != null && title.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.lg),
              GlowCard(
                padding: const EdgeInsets.all(LammaSpace.lg),
                child: Column(
                  children: [
                    LammaEmoji(aflamKindEmoji(r.kind), size: LammaIconSize.xl),
                    const SizedBox(height: LammaSpace.sm),
                    Text(
                      title,
                      style: LammaType.displaySm.copyWith(color: c.textPrimary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: LammaSpace.xs),
                    Text(
                      aflamKindLine(l10n, r.kind, r.origin),
                      style: LammaType.labelLg.copyWith(color: c.textSecondary),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: LammaSpace.xs),
                    Text(
                      r.source == 'auto' || v.picker == null || v.picker!.isEmpty
                          ? (r.source == 'auto' ? l10n.aflamPickedAuto : '')
                          : l10n.aflamPickedByLine(v.picker!),
                      style: LammaType.labelMd.copyWith(color: c.textMuted),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ],
            if (r.corrected) ...[
              const SizedBox(height: LammaSpace.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(LammaIcons.gavel, size: LammaIconSize.sm, color: c.textSecondary),
                  const SizedBox(width: LammaSpace.xs),
                  Flexible(
                    child: Text(
                      l10n.aflamCorrected,
                      style: LammaType.labelLg.copyWith(color: c.textSecondary),
                    ),
                  ),
                ],
              ),
            ],
            if (v.isHost && !r.forfeit) ...[
              const SizedBox(height: LammaSpace.lg),
              Text(
                l10n.aflamCountedWrong,
                style: LammaType.labelLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.xs),
              Center(
                child: LammaButton(
                  label: r.guessed ? l10n.aflamOverrideMissed : l10n.aflamOverrideGot,
                  icon: const Icon(LammaIcons.gavel),
                  kind: LammaButtonKind.secondary,
                  size: LammaButtonSize.md,
                  expand: false,
                  loading: _busy,
                  onPressed: _busy ? null : () => _override(guessed: !r.guessed),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// PODIUM and after: the side that won, the final score, the awards and
/// every title of the game with who acted it.
class AflamWinnerView extends ConsumerWidget {
  const AflamWinnerView({required this.matchId, required this.roomId, super.key});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          game: s.aflam,
          awards: s.podium?.awards ?? const <MatchAward>[],
          xp: s.me == null ? null : s.podium?.xp[s.me],
          standings: s.podium?.standings ?? s.standings,
        ),
      ),
    );
    final game = v.game;
    if (game == null) return const SizedBox.shrink();
    final names = {for (final p in v.standings) p.userId: p.name};
    final winner = game.winnerTeam;
    final pane = context.pane(winner == null ? PaneHue.slate : aflamTeamHue(winner));
    final turns = game.turns.where((t) => (t.title ?? '').isNotEmpty).toList();
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        GlassPane(
          hue: winner == null ? PaneHue.slate : aflamTeamHue(winner),
          hero: true,
          child: Column(
            children: [
              const LammaEmoji('🏆', size: 64),
              const SizedBox(height: LammaSpace.sm),
              if (winner != null)
                Text(
                  l10n.aflamWinner(aflamTeamLabel(context, ref, roomId, winner)),
                  style: LammaType.displayMd.copyWith(color: pane.on),
                  textAlign: TextAlign.center,
                ),
              const SizedBox(height: LammaSpace.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final team in const [0, 1]) ...[
                    if (team == 1)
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
                            '${game.scoreOf(team)}',
                            style: LammaType.numberScore.copyWith(color: pane.on),
                            textDirection: TextDirection.ltr,
                          ),
                          Text(
                            aflamTeamLabel(context, ref, roomId, team),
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
        if (v.awards.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          GlowCard(
            padding: const EdgeInsets.symmetric(vertical: LammaSpace.sm),
            child: Column(
              children: [
                for (final a in v.awards)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: LammaSpace.lg,
                      vertical: LammaSpace.sm,
                    ),
                    child: Row(
                      children: [
                        LammaEmoji(aflamAwardEmoji(a.key), size: LammaIconSize.xl),
                        const SizedBox(width: LammaSpace.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                aflamAwardLabel(l10n, a.key),
                                style: LammaType.labelMd.copyWith(color: c.textSecondary),
                              ),
                              Text(
                                a.name.isNotEmpty ? a.name : (names[a.userId] ?? ''),
                                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (turns.isNotEmpty) ...[
          const SizedBox(height: LammaSpace.lg),
          Text(l10n.aflamTurnsTitle, style: LammaType.titleLg.copyWith(color: c.textPrimary)),
          const SizedBox(height: LammaSpace.sm),
          GlowCard(
            padding: const EdgeInsets.symmetric(vertical: LammaSpace.sm),
            child: Column(
              children: [
                for (final t in turns) _TurnRow(turn: t, actor: names[t.actorUserId] ?? ''),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// One title of the game: which side had it, who acted it and whether it was said.
class _TurnRow extends StatelessWidget {
  const _TurnRow({required this.turn, required this.actor});

  final AflamTurnRecord turn;
  final String actor;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final guessed = turn.outcome == 'guessed';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.sm),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: aflamTeamColor(context, turn.team),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  turn.title ?? '',
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (actor.isNotEmpty)
                  Text(
                    actor,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Tooltip(
            message: aflamOutcomeLabel(context.l10n, turn.outcome),
            child: Icon(
              guessed ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
              size: LammaIconSize.md,
              color: guessed ? c.correct : c.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Under the winner: the host starts the next game with the same teams;
/// everyone can go back to the room.
class AflamWinnerBar extends StatelessWidget {
  const AflamWinnerBar({
    required this.isHost,
    required this.onPlayAgain,
    required this.onBack,
    super.key,
  });

  final bool isHost;
  final VoidCallback onPlayAgain;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.gutter,
          LammaSpace.sm,
          LammaSpace.gutter,
          LammaSpace.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isHost) ...[
              LammaButton(
                label: l10n.playAgain,
                icon: const Icon(LammaIcons.replay),
                onPressed: onPlayAgain,
              ),
              const SizedBox(height: LammaSpace.sm),
            ],
            LammaButton(
              label: l10n.aflamBackToRoom,
              kind: isHost ? LammaButtonKind.secondary : LammaButtonKind.primary,
              onPressed: onBack,
            ),
          ],
        ),
      ),
    );
  }
}
