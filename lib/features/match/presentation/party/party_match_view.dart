import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../call/presentation/call_widgets.dart';
import '../../../play/prompts/prompt_view.dart';
import '../../../quiz/data/quiz_repository.dart';
import '../../../rooms/presentation/room_player_sheet.dart';
import '../../../rooms/presentation/room_reactions_view.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../match_widgets.dart';
import 'party_action_bar.dart';
import 'party_finale_views.dart';
import 'party_format.dart';
import 'party_header.dart';
import 'party_judge_view.dart';
import 'party_parts.dart';
import 'party_players_card.dart';
import 'party_question_view.dart';
import 'party_scores_view.dart';
import 'party_winner_view.dart';
import 'wager_grid.dart';

/// A party from the countdown to the winner. Every screen has the same three
/// parts: the header, the stage in the middle, and the sheet at the foot with
/// the host's next step. Which stage shows follows the server's phase.
class PartyMatchView extends ConsumerWidget {
  const PartyMatchView({required this.matchId, super.key, this.roomId});

  final String matchId;
  final String? roomId;

  Future<void> _confirmQuit(BuildContext context, {required bool host}) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.quitPartyConfirm),
        content: Text(host ? l10n.quitPartyBodyHost : l10n.quitPartyBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: ctx.colors.wrong),
            child: Text(l10n.quitParty),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) context.pop(MatchExit.quit);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final provider = matchControllerProvider(matchId);
    final v = ref.watch(
      provider.select(
        (s) => (
          stage: partyStageOf(s),
          itemIdx: s.phase.itemIdx,
          over: s.phaseKind.isOver,
          lang: s.started?.quiz['lang'] as String?,
          quizId: s.started?.quizId,
          // A host line belongs to the moment it was said in: it leaves with the phase.
          line: s.hostLinePhaseSeq == s.phase.phaseSeq ? s.hostLine : null,
          lineSeq: s.hostLineSeq,
        ),
      ),
    );
    ref
      ..listen(provider.select((s) => s.hostUserId), (prev, next) {
        if (prev == null || next == null || prev == next) return;
        final s = ref.read(provider);
        if (next == s.me) {
          showToastShort(context, l10n.youAreHostNow);
        } else {
          final name = s.standingOf(next)?.name;
          if (name != null && name.isNotEmpty) showToastShort(context, l10n.hostChanged(name));
        }
      })
      ..listen(provider.select((s) => s.correctionSeq), (_, _) {
        final s = ref.read(provider);
        final who = s.lastCorrectedUserId;
        if (s.isHost || who == null) return;
        showToastShort(context, l10n.verdictChanged(s.standingOf(who)?.name ?? ''));
      });
    // Quiz content keeps its own direction, whatever the app's.
    final quizLang =
        v.lang ??
        (v.quizId == null
            ? null
            : ref.watch(quizDetailProvider(v.quizId!).select((q) => q.value?.card.lang)));
    final direction = AppLocale.directionFor(quizLang ?? ref.watch(localeControllerProvider).wire);
    final Widget stage = switch (v.stage) {
      PartyStage.loading => const Center(child: Mascot(size: 100, mood: MascotMood.thinking)),
      PartyStage.starting => _CountdownStage(matchId: matchId),
      PartyStage.intro => _IntroStage(matchId: matchId, direction: direction),
      PartyStage.answering => PartyQuestionView(matchId: matchId, direction: direction),
      PartyStage.waiting => _WaitingStage(matchId: matchId, direction: direction),
      PartyStage.judging => PartyJudgeView(matchId: matchId, direction: direction),
      PartyStage.scores => PartyScoresView(matchId: matchId),
      PartyStage.vote => PartyVoteView(matchId: matchId),
      PartyStage.stake => PartyStakeView(matchId: matchId),
      PartyStage.stakes => PartyStakesView(matchId: matchId),
      PartyStage.winner => PartyWinnerView(matchId: matchId, roomId: roomId),
      PartyStage.paused => const Center(child: LammaEmoji('⏸', size: 52)),
      PartyStage.aborted => Center(
        child: LammaButton(label: l10n.ok, expand: false, onPressed: () => context.pop()),
      ),
    };
    final room = roomId;
    return PopScope(
      canPop: v.over,
      child: LammaScaffold(
        accent: c.coral,
        bottom: PartyActionBar(
          matchId: matchId,
          onPlayAgain: () => context.pop(MatchExit.again),
          onChangePack: room == null ? null : () => context.pop(MatchExit.change),
          onQuit: () => context.pop(MatchExit.quit),
        ),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, box) {
              // With the keyboard up on a small phone the question keeps the room: the faces
              // wait, and the call's buttons take the title's place in the header.
              final tight = keyboardLeavesLittle(context, box);
              return Column(
                children: [
                  PartyHeader(
                    matchId: matchId,
                    callRoomId: tight ? room : null,
                    onQuit: () => _confirmQuit(context, host: ref.read(provider).isHost),
                    onEndGame: room == null ? null : () => confirmEndGame(context, ref, matchId),
                  ),
                  if (room != null && !tight)
                    VideoStrip(
                      roomId: room,
                      compact: v.stage == PartyStage.answering,
                      onParticipantTap: (id) =>
                          showRoomPlayerSheet(context, ref, roomId: room, userId: id),
                    ),
                  if (room != null && !tight)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
                      child: RepaintBoundary(child: RoomBar(roomId: room)),
                    ),
                  AnimatedSize(
                    duration: context.motion.structure ? Motion.base : Duration.zero,
                    curve: Motion.standard,
                    alignment: Alignment.topCenter,
                    child: v.line != null && v.stage != PartyStage.answering
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(
                              LammaSpace.gutter,
                              LammaSpace.xs,
                              LammaSpace.gutter,
                              0,
                            ),
                            child: HostBubble(
                              key: ValueKey(v.lineSeq),
                              text: v.line!.text,
                              mood: HostBubble.moodOf(v.line!.mood),
                              direction: direction,
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: context.motion.structure ? Motion.enter : Duration.zero,
                      child: KeyedSubtree(
                        key: ValueKey('${v.stage.name}-${v.itemIdx}'),
                        child: stage,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// STARTING: the quiz, Nour and the seconds until the first question.
class _CountdownStage extends ConsumerWidget {
  const _CountdownStage({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    // Only this phase's deadline: while the stage fades out, the next phase's
    // would show as a count of its own.
    final (title, endsAt) = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (s.started?.quizTitle ?? '', s.phaseKind == MatchPhase.starting ? s.endsAt : null),
      ),
    );
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Mascot(size: 110, mood: MascotMood.celebrate),
            const SizedBox(height: LammaSpace.md),
            if (title.isNotEmpty)
              Text(
                title,
                style: LammaType.displaySm.copyWith(color: c.textPrimary),
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: LammaSpace.lg),
            Text(
              context.l10n.startingIn,
              style: LammaType.titleLg.copyWith(color: c.textSecondary),
            ),
            SecondsLeft(
              deadline: endsAt?.subtract(Duration(milliseconds: offset)),
              style: LammaType.displayXl.copyWith(color: c.saffronText, fontSize: 72, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}

/// ROUND_INTRO: which question is coming, and a first look at it.
class _IntroStage extends ConsumerWidget {
  const _IntroStage({required this.matchId, required this.direction});

  final String matchId;
  final TextDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final (item, idx, total) = ref.watch(
      matchControllerProvider(matchId).select((s) => (s.item, s.phase.itemIdx, s.itemCount)),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PopIn(
              child: Text(
                context.l10n.questionOf(idx + 1, total),
                style: LammaType.displayLg.copyWith(color: c.saffronText),
                textAlign: TextAlign.center,
              ),
            ),
            if (item != null && item.itemIdx == idx) ...[
              const SizedBox(height: LammaSpace.lg),
              PromptView(
                prompt: item.item.prompt,
                direction: direction,
                mediaUrl: matchMediaUrl(item, item.item.prompt.mediaId),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The question with its answers coming in: for a player who has sent, a
/// host who referees, and everyone once answers are closed.
class _WaitingStage extends ConsumerWidget {
  const _WaitingStage({required this.matchId, required this.direction});

  final String matchId;
  final TextDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (item, total, finale, canChange) = ref.watch(
      matchControllerProvider(matchId)
          .select((s) => (s.item, s.itemCount, s.isFinaleItem, s.canChangePick)),
    );
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        if (item != null) ...[
          PartyQuestionCard(
            item: item,
            total: total,
            direction: direction,
            compact: true,
            finale: finale,
          ),
          const SizedBox(height: LammaSpace.md),
        ],
        if (canChange) ...[
          _ChangeValueCard(matchId: matchId),
          const SizedBox(height: LammaSpace.md),
        ],
        PartyPlayersCard(matchId: matchId),
      ],
    );
  }
}

/// The values again after Send: the one riding on the answer is lit, and any
/// other unspent one takes its place until the question closes.
class _ChangeValueCard extends ConsumerStatefulWidget {
  const _ChangeValueCard({required this.matchId});

  final String matchId;

  @override
  ConsumerState<_ChangeValueCard> createState() => _ChangeValueCardState();
}

class _ChangeValueCardState extends ConsumerState<_ChangeValueCard> {
  bool _busy = false;

  Future<void> _change(int value) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    final ok = await ref.read(matchControllerProvider(widget.matchId).notifier).changePick(value);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) showToastShort(context, l10n.wagerSpent);
  }

  @override
  Widget build(BuildContext context) {
    final q = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (total: s.itemCount, used: s.picksUsed, outcomes: s.pickOutcomes, pick: s.pick),
      ),
    );
    return WagerCard(
      grid: WagerGrid(
        count: q.total,
        used: q.used,
        outcomes: q.outcomes,
        chosen: q.pick,
        enabled: !_busy,
        onPick: _change,
      ),
      hint: context.l10n.changeValueHint,
    );
  }
}
