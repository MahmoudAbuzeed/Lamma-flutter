import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../match_widgets.dart';
import 'party_format.dart';

/// The sheet at the foot of a party screen. For the host it holds the one
/// thing that moves the game on; for everyone else, who the game waits for.
class PartyActionBar extends ConsumerStatefulWidget {
  const PartyActionBar({
    required this.matchId,
    required this.onPlayAgain,
    required this.onQuit,
    super.key,
    this.onChangePack,
  });

  final String matchId;
  final VoidCallback onPlayAgain;
  final VoidCallback onQuit;

  /// The host's way to the next game on another pack, with the same people;
  /// null where no room is under the match.
  final VoidCallback? onChangePack;

  @override
  ConsumerState<PartyActionBar> createState() => _PartyActionBarState();
}

class _PartyActionBarState extends ConsumerState<PartyActionBar> {
  /// The phase whose button was tapped; its ack or the next phase clears it.
  int? _busySeq;

  Future<void> _next(int phaseSeq) async {
    setState(() => _busySeq = phaseSeq);
    final provider = matchControllerProvider(widget.matchId);
    final err = await ref.read(provider.notifier).next();
    if (!mounted) return;
    // Normally the next phase has arrived by now and the button is gone; if
    // nothing moved, give the button back.
    if (ref.read(provider).phase.phaseSeq == phaseSeq) setState(() => _busySeq = null);
    if (err != null) showToastShort(context, err.message.isEmpty ? err.code : err.message);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final a = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (
          stage: partyStageOf(s),
          phase: s.phaseKind,
          seq: s.phase.phaseSeq,
          host: s.isHost,
          referee: s.isReferee,
          table: s.isTable,
          hostName: s.standingOf(s.hostUserId ?? '')?.name,
          last: s.phase.itemIdx + 1 >= s.itemCount,
          spectating: s.spectating,
        ),
      ),
    );
    final busy = _busySeq == a.seq;
    final (String, IconData, LammaButtonKind)? step = !a.host
        ? null
        : switch (a.stage) {
            PartyStage.waiting when a.phase == MatchPhase.question && a.referee => (
              l10n.closeAnswers,
              LammaIcons.lock,
              LammaButtonKind.secondary,
            ),
            PartyStage.waiting when a.phase == MatchPhase.locked && a.table => (
              l10n.seeAnswer,
              LammaIcons.eye,
              LammaButtonKind.primary,
            ),
            PartyStage.judging => (
              a.table ? l10n.submitAnswers : (a.last ? l10n.continuePlaying : l10n.nextQuestion),
              a.table ? LammaIcons.check : LammaIcons.arrowForward,
              LammaButtonKind.primary,
            ),
            PartyStage.scores => (
              a.last ? l10n.continuePlaying : l10n.nextQuestion,
              LammaIcons.arrowForward,
              LammaButtonKind.primary,
            ),
            PartyStage.vote => (l10n.closeVote, LammaIcons.vote, LammaButtonKind.secondary),
            PartyStage.stake when a.referee => (
              l10n.continuePlaying,
              LammaIcons.arrowForward,
              LammaButtonKind.secondary,
            ),
            PartyStage.stakes => (
              l10n.goFinalQuestion,
              LammaIcons.arrowForward,
              LammaButtonKind.primary,
            ),
            _ => null,
          };
    // What everyone else is told while the game waits.
    final waitingOn = switch (a.stage) {
      PartyStage.waiting when a.phase == MatchPhase.question => l10n.waitingForOthers,
      PartyStage.waiting when a.table => _forHost(l10n, a.hostName),
      PartyStage.judging || PartyStage.scores || PartyStage.stakes => _forHost(l10n, a.hostName),
      _ => null,
    };
    final Widget? content;
    if (a.stage == PartyStage.winner) {
      final again = LammaButton(
        label: l10n.playAgain,
        icon: const Icon(LammaIcons.replay),
        onPressed: widget.onPlayAgain,
      );
      final changePack = a.host ? widget.onChangePack : null;
      content = changePack == null
          ? Row(
              children: [
                Expanded(child: again),
                const SizedBox(width: LammaSpace.md),
                LammaButton(
                  label: l10n.quitParty,
                  kind: LammaButtonKind.ghost,
                  expand: false,
                  onPressed: widget.onQuit,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(child: again),
                    const SizedBox(width: LammaSpace.sm),
                    Expanded(
                      child: LammaButton(
                        label: l10n.anotherPack,
                        icon: const Icon(LammaIcons.swap),
                        kind: LammaButtonKind.secondary,
                        onPressed: changePack,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: LammaSpace.xs),
                LammaButton(
                  label: l10n.quitParty,
                  kind: LammaButtonKind.ghost,
                  size: LammaButtonSize.md,
                  expand: false,
                  onPressed: widget.onQuit,
                ),
              ],
            );
    } else if (step != null) {
      content = LammaButton(
        label: step.$1,
        icon: Icon(step.$2),
        kind: step.$3,
        loading: busy,
        onPressed: busy ? null : () => _next(a.seq),
      );
    } else if (waitingOn != null || a.spectating) {
      content = Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Mascot(size: 36, mood: MascotMood.thinking),
          const SizedBox(width: LammaSpace.sm),
          Flexible(
            child: Text(
              waitingOn ?? l10n.spectatingLabel,
              style: LammaType.labelLg.copyWith(color: c.textSecondary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    } else {
      content = null;
    }
    if (content == null) return const SizedBox.shrink();
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(LammaRadius.xl)),
          side: BorderSide(color: c.hairline),
        ),
        shadows: LammaGlow.paper(context),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LammaSpace.gutter,
            LammaSpace.lg,
            LammaSpace.gutter,
            LammaSpace.md,
          ),
          child: content,
        ),
      ),
    );
  }

  static String _forHost(L10n l10n, String? name) =>
      name == null || name.isEmpty ? l10n.hostReviewing : l10n.waitingForNamed(name);
}
