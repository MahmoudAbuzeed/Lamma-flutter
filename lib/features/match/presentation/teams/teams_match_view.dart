import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../call/data/call_controller.dart';
import '../../../call/presentation/call_widgets.dart';
import '../../../play/hud/play_hud.dart';
import '../../../rooms/presentation/room_player_sheet.dart';
import '../../../rooms/presentation/team_look.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import '../match_widgets.dart';
import '../party/party_parts.dart' show PartyQuestionCard, SecondsLeft;
import 'team_question_view.dart';
import 'team_result_views.dart';

/// A match of two teams from the countdown to the winner: both scores on top
/// with who has locked, and under them the question the side answers
/// together. While a question is open the side's voices are its own.
class TeamsMatchView extends ConsumerStatefulWidget {
  const TeamsMatchView({required this.matchId, super.key, this.roomId});

  final String matchId;
  final String? roomId;

  @override
  ConsumerState<TeamsMatchView> createState() => _TeamsMatchViewState();
}

class _TeamsMatchViewState extends ConsumerState<TeamsMatchView> {
  /// Held from the start: everyone hears everyone again when this screen
  /// goes, and `ref` cannot be read by then.
  CallController? _call;

  @override
  void initState() {
    super.initState();
    final room = widget.roomId;
    if (room != null) _call = ref.read(callControllerProvider(room).notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _voices(ref.read(matchControllerProvider(widget.matchId)));
    });
  }

  @override
  void dispose() {
    _call?.confide(null);
    super.dispose();
  }

  /// While a question is open only my side hears me.
  void _voices(LiveMatchState s) {
    final side = s.phaseKind == MatchPhase.question ? s.teamPlay?.row(s.myTeam) : null;
    _call?.confide(
      side == null
          ? null
          : {
              for (final id in side.members)
                if (id != s.me) id,
            },
    );
  }

  Future<void> _quit() async {
    if (await confirmQuitMatch(context) && mounted) context.pop(MatchExit.quit);
  }

  void _listen() {
    final l10n = context.l10n;
    final provider = matchControllerProvider(widget.matchId);
    ref
      ..listen(
        provider.select(
          (s) => (s.phaseKind, s.myTeam, s.teamPlay?.row(s.myTeam)?.members.join(',')),
        ),
        (_, _) => _voices(ref.read(provider)),
      )
      ..listen(provider.select((s) => s.reveal), (prev, next) {
        final s = ref.read(provider);
        if (next == null || prev != null || !s.revealFresh) return;
        final right = next.perTeam.any((t) => t.team == s.myTeam && t.isCorrect);
        if (!right) return;
        ref.read(sfxServiceProvider).play(Sfx.correct);
        ref.read(hapticsProvider).correct();
      })
      ..listen(provider.select((s) => (s.myTeam, s.isCaptain)), (prev, next) {
        // The armband came to me mid-game, not with the game itself.
        if (prev?.$1 == null || prev!.$2 || !next.$2) return;
        if (!ref.read(provider).phaseKind.isOver) showToastShort(context, l10n.teamNowCaptain);
      })
      ..listen(provider.select((s) => s.hostUserId), (prev, next) {
        if (prev == null || next == null || prev == next) return;
        final s = ref.read(provider);
        final name = s.standingOf(next)?.name ?? '';
        if (next == s.me) {
          showToastShort(context, l10n.youAreHostNow);
        } else if (name.isNotEmpty) {
          showToastShort(context, l10n.hostChanged(name));
        }
      });
  }

  /// Under this height the keyboard is up on any phone the app runs on.
  static const double _tightHeight = 480;

  @override
  Widget build(BuildContext context) {
    _listen();
    final c = context.colors;
    final l10n = context.l10n;
    final room = widget.roomId;
    final v = ref.watch(
      matchControllerProvider(widget.matchId).select(
        (s) => (
          phase: s.phaseKind,
          itemIdx: s.phase.itemIdx,
          over: s.phaseKind.isOver,
          podium: s.podium != null,
          isHost: s.isHost,
          lang: s.started?.quiz['lang'] as String?,
          line: s.hostLine,
          lineSeq: s.hostLineSeq,
        ),
      ),
    );
    final direction = AppLocale.directionFor(v.lang ?? ref.watch(localeControllerProvider).wire);
    final answering = v.phase == MatchPhase.question || v.phase == MatchPhase.locked;
    final showWinner = v.phase == MatchPhase.podium || (v.over && v.podium);
    final Widget stage = switch (v.phase) {
      _ when showWinner => TeamWinnerView(matchId: widget.matchId),
      MatchPhase.starting => _Starting(matchId: widget.matchId),
      MatchPhase.roundIntro => _Intro(matchId: widget.matchId, direction: direction),
      MatchPhase.question ||
      MatchPhase.locked => TeamQuestionView(matchId: widget.matchId, direction: direction),
      MatchPhase.reveal => TeamRevealView(matchId: widget.matchId, direction: direction),
      MatchPhase.leaderboard => ListView(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        children: [TeamTable(matchId: widget.matchId)],
      ),
      MatchPhase.paused => const Center(child: LammaEmoji('⏸', size: 52)),
      MatchPhase.aborted || MatchPhase.ended => Center(
        child: LammaButton(label: l10n.ok, expand: false, onPressed: () => context.pop()),
      ),
      _ => const Center(child: Mascot(size: 100, mood: MascotMood.thinking)),
    };
    return PopScope(
      canPop: v.over,
      child: LammaScaffold(
        accent: c.saffron,
        bottom: showWinner
            ? MatchOverBar(
                isHost: v.isHost,
                onPlayAgain: () => context.pop(MatchExit.again),
                onBack: () => context.pop(),
              )
            : null,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, box) {
              // With the keyboard up the question keeps the room.
              final tight = box.maxHeight < _tightHeight;
              return Column(
                children: [
                  _Header(
                    matchId: widget.matchId,
                    onQuit: _quit,
                    onEndGame: room == null
                        ? null
                        : () => confirmEndGame(context, ref, widget.matchId),
                  ),
                  if (room != null && !tight)
                    VideoStrip(
                      roomId: room,
                      compact: answering,
                      onParticipantTap: (id) =>
                          showRoomPlayerSheet(context, ref, roomId: room, userId: id),
                    ),
                  if (v.line case final line? when !answering && !tight)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        LammaSpace.gutter,
                        LammaSpace.xs,
                        LammaSpace.gutter,
                        0,
                      ),
                      child: HostBubble(
                        key: ValueKey(v.lineSeq),
                        text: line.text,
                        mood: HostBubble.moodOf(line.mood),
                        direction: direction,
                      ),
                    ),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: context.motion.structure ? Motion.enter : Duration.zero,
                      child: KeyedSubtree(
                        // The question keeps what was typed as it goes from open to locked.
                        key: ValueKey(
                          showWinner
                              ? 'winner'
                              : '${answering ? 'question' : v.phase.name}-${v.itemIdx}',
                        ),
                        child: stage,
                      ),
                    ),
                  ),
                  if (room != null && !showWinner && !tight)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        LammaSpace.gutter,
                        LammaSpace.xs,
                        LammaSpace.gutter,
                        LammaSpace.sm,
                      ),
                      child: SafeArea(
                        top: false,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _PrivateVoice(matchId: widget.matchId, roomId: room),
                            RepaintBoundary(child: CallBar(roomId: room)),
                          ],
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

/// Said over the call's buttons while only my side hears me.
class _PrivateVoice extends ConsumerWidget {
  const _PrivateVoice({required this.matchId, required this.roomId});

  final String matchId;
  final String roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final private = ref.watch(
      matchControllerProvider(matchId)
          .select((s) => s.phaseKind == MatchPhase.question && s.myTeam != null),
    );
    final talking = ref.watch(
      callControllerProvider(roomId).select((s) => s.status == CallStatus.connected && s.micOn),
    );
    if (!private || !talking) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.xs),
      child: Row(
        children: [
          Icon(LammaIcons.lock, size: LammaIconSize.sm, color: c.textSecondary),
          const SizedBox(width: LammaSpace.xs),
          Flexible(
            child: Text(
              context.l10n.teamVoicePrivate,
              style: LammaType.labelMd.copyWith(color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

/// The clock, both scores with a lock on the side that has answered, where
/// the game is, and the menu.
class _Header extends ConsumerWidget {
  const _Header({required this.matchId, required this.onQuit, required this.onEndGame});

  final String matchId;
  final VoidCallback onQuit;
  final VoidCallback? onEndGame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final h = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          phase: s.phaseKind,
          endsAt: s.phase.endsAt,
          itemMs: s.itemTimeMs,
          play: s.teamPlay,
          myTeam: s.myTeam,
          over: s.phaseKind.isOver,
          canEnd: s.canEndGame,
        ),
      ),
    );
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    final deadline = h.phase == MatchPhase.question && h.endsAt != null
        ? DateTime.fromMillisecondsSinceEpoch(h.endsAt! - offset)
        : null;
    final answering = h.phase == MatchPhase.question || h.phase == MatchPhase.locked;
    Widget score(int team) {
      final locked = answering && (h.play?.locked.contains(team) ?? false);
      final custom = h.play?.row(team)?.name;
      return Expanded(
        child: TeamScorePill(
          team: team,
          name: teamLabel(l10n, team, custom: custom),
          shortName: teamShortLabel(l10n, team, custom: custom),
          score: h.play?.scoreOf(team) ?? 0,
          lit: locked,
          mine: h.myTeam == team,
          mark: locked ? (icon: LammaIcons.lock, label: l10n.teamAnswerLocked) : null,
        ),
      );
    }

    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        LammaSpace.gutter,
        LammaSpace.xs,
        LammaSpace.xs,
        LammaSpace.xs,
      ),
      child: Row(
        children: [
          SizedBox(
            width: 46,
            height: 46,
            child: deadline == null
                ? Center(
                    child: Icon(LammaIcons.live, color: c.textMuted, size: LammaIconSize.lg),
                  )
                : TimerRing(
                    key: ValueKey(h.endsAt),
                    deadline: deadline,
                    totalMs: h.itemMs,
                    onExpired: () {},
                    size: 46,
                  ),
          ),
          const SizedBox(width: LammaSpace.sm),
          score(0),
          const SizedBox(width: LammaSpace.xs),
          score(1),
          MatchMenu(
            matchId: matchId,
            onQuit: h.over ? null : onQuit,
            onEndGame: h.canEnd ? onEndGame : null,
          ),
        ],
      ),
    );
  }
}

/// STARTING: the pack, who plays on which side, and the count.
class _Starting extends ConsumerWidget {
  const _Starting({required this.matchId});

  final String matchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final v = ref.watch(
      matchControllerProvider(matchId)
          .select((s) => (title: s.started?.quizTitle ?? '', endsAt: s.endsAt)),
    );
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        Text(
          v.title,
          style: LammaType.displaySm.copyWith(color: c.textPrimary),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: LammaSpace.lg),
        TeamTable(matchId: matchId, scores: false),
        const SizedBox(height: LammaSpace.lg),
        Text(
          context.l10n.startingIn,
          style: LammaType.titleLg.copyWith(color: c.textSecondary),
          textAlign: TextAlign.center,
        ),
        Center(
          child: SecondsLeft(
            deadline: v.endsAt?.subtract(Duration(milliseconds: offset)),
            style: LammaType.displayXl.copyWith(color: c.saffronText, fontSize: 72, height: 1.1),
          ),
        ),
      ],
    );
  }
}

/// ROUND_INTRO: the question alone, to be read before the answers open.
class _Intro extends ConsumerWidget {
  const _Intro({required this.matchId, required this.direction});

  final String matchId;
  final TextDirection direction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(
      matchControllerProvider(matchId)
          .select((s) => (item: s.item, itemIdx: s.phase.itemIdx, total: s.itemCount)),
    );
    final item = v.item;
    // The last question can still be here while the next one is on its way.
    if (item == null || item.itemIdx != v.itemIdx) {
      return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
    }
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        PopIn(
          child: PartyQuestionCard(item: item, total: v.total, direction: direction),
        ),
      ],
    );
  }
}
