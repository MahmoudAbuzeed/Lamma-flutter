import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/data/call_controller.dart';
import '../../call/presentation/call_widgets.dart';
import '../../match/data/match_controller.dart';
import '../../match/domain/match_models.dart';
import '../../match/presentation/match_widgets.dart';
import '../../match/presentation/party/party_parts.dart' show SecondsLeft;
import '../../play/hud/play_hud.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/presentation/room_player_sheet.dart';
import '../domain/aflam_models.dart';
import 'aflam_act_view.dart';
import 'aflam_format.dart';
import 'aflam_pick_view.dart';
import 'aflam_result_view.dart';

/// A side's name as the room has it, or the app's own for its colour.
String aflamTeamLabel(BuildContext context, WidgetRef ref, String? roomId, int team) {
  final custom = roomId == null
      ? null
      : ref.watch(roomControllerProvider(roomId).select((s) => s.state?.teamName(team)));
  return aflamTeamName(context.l10n, team, custom: custom);
}

/// When a server instant falls on this phone's clock.
DateTime? aflamLocalTime(WidgetRef ref, int? serverMs) {
  if (serverMs == null) return null;
  final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
  return DateTime.fromMillisecondsSinceEpoch(serverMs - offset);
}

/// An Aflam game from the countdown to the winner: the two scores on top, and
/// under them whatever the turn asks of this player (name a title, act it,
/// guess it, or watch).
class AflamMatchView extends ConsumerStatefulWidget {
  const AflamMatchView({required this.matchId, super.key, this.roomId});

  final String matchId;
  final String? roomId;

  @override
  ConsumerState<AflamMatchView> createState() => _AflamMatchViewState();
}

class _AflamMatchViewState extends ConsumerState<AflamMatchView> {
  /// Held from the start: the call is put back as it was when this screen
  /// goes, and `ref` cannot be read by then.
  CallController? _call;

  @override
  void initState() {
    super.initState();
    final room = widget.roomId;
    if (room != null) _call = ref.read(callControllerProvider(room).notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _direct(ref.read(matchControllerProvider(widget.matchId)));
    });
  }

  @override
  void dispose() {
    final call = _call;
    if (call != null) {
      call
        ..hush(const {})
        ..spotlight(null);
      unawaited(call.setOnStage(onStage: false));
    }
    super.dispose();
  }

  /// What the call does for the turn: the actor's camera is the screen, and
  /// the side on stage does not hear the other side agree on a title.
  void _direct(LiveMatchState s) {
    final call = _call;
    final game = s.aflam;
    if (call == null || game == null) return;
    final part = s.aflamPart;
    final acting = s.phaseKind == MatchPhase.aflamAct;
    final picking = s.phaseKind == MatchPhase.aflamPick;
    unawaited(call.setOnStage(onStage: acting && part == AflamPart.actor));
    call
      ..spotlight(acting ? game.actorUserId : null)
      ..hush(
        picking && (part == AflamPart.actor || part == AflamPart.guesser)
            ? {
                for (final p in s.standings)
                  if (p.team == game.pickingTeam) p.userId,
              }
            : const {},
      );
  }

  void _sound(MatchPhase phase, AflamGame? game) {
    final sfx = ref.read(sfxServiceProvider);
    switch (phase) {
      case MatchPhase.aflamAct:
        sfx.play(Sfx.go, volume: 0.5);
      case MatchPhase.aflamResult:
        final guessed = game?.result?.guessed ?? false;
        sfx.play(guessed ? Sfx.correct : Sfx.timerEnd);
        if (guessed) ref.read(hapticsProvider).correct();
      default:
        break;
    }
  }

  Future<void> _confirmQuit() async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.quitPartyConfirm),
        content: Text(l10n.quitPartyBody),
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
    if (ok == true && mounted) context.pop(MatchExit.quit);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final provider = matchControllerProvider(widget.matchId);
    final room = widget.roomId;
    final v = ref.watch(
      provider.select(
        (s) => (
          phase: s.phaseKind,
          turnIdx: s.aflam?.turnIdx ?? -1,
          loaded: s.aflam != null,
          over: s.phaseKind.isOver,
          winner: s.podium != null || s.aflam?.winnerTeam != null,
          isHost: s.isHost,
        ),
      ),
    );
    ref
      ..listen(
        provider.select((s) => (s.phaseKind, s.aflam?.turnIdx, s.aflamPart, s.aflam?.actorUserId)),
        (prev, next) {
          final s = ref.read(provider);
          _direct(s);
          if (prev?.$1 != next.$1) _sound(next.$1, s.aflam);
        },
      )
      ..listen(provider.select((s) => s.hostUserId), (prev, next) {
        if (prev == null || next == null || prev == next) return;
        final s = ref.read(provider);
        if (next == s.me) {
          showToastShort(context, l10n.youAreHostNow);
        } else {
          final name = s.standingOf(next)?.name;
          if (name != null && name.isNotEmpty) showToastShort(context, l10n.hostChanged(name));
        }
      });
    final showWinner = v.phase == MatchPhase.podium || (v.over && v.winner);
    final Widget stage = switch (v.phase) {
      _ when !v.loaded => const Center(child: Mascot(size: 100, mood: MascotMood.thinking)),
      _ when showWinner => AflamWinnerView(matchId: widget.matchId, roomId: room),
      MatchPhase.starting => _Starting(matchId: widget.matchId, roomId: room),
      MatchPhase.aflamPick => AflamPickView(matchId: widget.matchId, roomId: room),
      MatchPhase.aflamAct => AflamActView(matchId: widget.matchId, roomId: room),
      MatchPhase.aflamResult => AflamResultView(matchId: widget.matchId, roomId: room),
      MatchPhase.paused => Center(
        child: Padding(
          padding: const EdgeInsets.all(LammaSpace.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LammaEmoji('⏸', size: 52),
              const SizedBox(height: LammaSpace.md),
              Text(
                l10n.aflamPaused,
                style: LammaType.bodyLg.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
      MatchPhase.aborted || MatchPhase.ended => Center(
        child: LammaButton(label: l10n.ok, expand: false, onPressed: () => context.pop()),
      ),
      _ => const Center(child: Mascot(size: 100, mood: MascotMood.thinking)),
    };
    // The stage has its own picture of the actor and of everyone else; the
    // other screens show who is on camera the usual way.
    final onStage = v.loaded && v.phase == MatchPhase.aflamAct && !showWinner;
    return PopScope(
      canPop: v.over,
      child: LammaScaffold(
        accent: c.coral,
        bottom: showWinner
            ? AflamWinnerBar(
                isHost: v.isHost,
                onPlayAgain: () => context.pop(MatchExit.again),
                onBack: () => context.pop(),
              )
            : null,
        body: SafeArea(
          bottom: false,
          // With the keyboard up the stage keeps the room: the faces and the
          // call's buttons wait until it is down.
          child: LayoutBuilder(
            builder: (context, box) => _body(
              context,
              v: (phase: v.phase, turnIdx: v.turnIdx, showWinner: showWinner, onStage: onStage),
              stage: stage,
              tight: box.maxHeight < _tightHeight,
            ),
          ),
        ),
      ),
    );
  }

  /// Under this height the keyboard is up on any phone the app runs on.
  static const double _tightHeight = 480;

  Widget _body(
    BuildContext context, {
    required ({MatchPhase phase, int turnIdx, bool showWinner, bool onStage}) v,
    required Widget stage,
    required bool tight,
  }) {
    final room = widget.roomId;
    final showWinner = v.showWinner;
    final onStage = v.onStage;
    return Column(
      children: [
        _Header(
          matchId: widget.matchId,
          roomId: room,
          onQuit: _confirmQuit,
          onEndGame: room == null ? null : () => confirmEndGame(context, ref, widget.matchId),
        ),
        if (room != null && !onStage && !tight)
          VideoStrip(
            roomId: room,
            onParticipantTap: (id) => showRoomPlayerSheet(context, ref, roomId: room, userId: id),
          ),
        Expanded(
          child: AnimatedSwitcher(
            duration: context.motion.structure ? Motion.enter : Duration.zero,
            child: KeyedSubtree(
              key: ValueKey('${showWinner ? 'winner' : v.phase.name}-${v.turnIdx}'),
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
              child: RepaintBoundary(child: CallBar(roomId: room)),
            ),
          ),
      ],
    );
  }
}

/// The clock of the phase, both scores against the target, and the menu.
class _Header extends ConsumerWidget {
  const _Header({
    required this.matchId,
    required this.roomId,
    required this.onQuit,
    required this.onEndGame,
  });

  final String matchId;
  final String? roomId;
  final VoidCallback onQuit;
  final VoidCallback? onEndGame;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final provider = matchControllerProvider(matchId);
    final h = ref.watch(
      provider.select(
        (s) => (
          phase: s.phaseKind,
          startedAt: s.phase.startedAt,
          endsAt: s.phase.endsAt,
          red: s.aflam?.scoreOf(0) ?? 0,
          blue: s.aflam?.scoreOf(1) ?? 0,
          target: s.aflam?.targetScore ?? aflamDefaultTarget,
          onStage: s.aflam?.team,
          myTeam: s.myTeam,
          over: s.phaseKind.isOver,
          canEnd: s.canEndGame,
        ),
      ),
    );
    final timed = switch (h.phase) {
      MatchPhase.starting ||
      MatchPhase.aflamPick ||
      MatchPhase.aflamAct ||
      MatchPhase.aflamResult => true,
      _ => false,
    };
    final deadline = timed ? aflamLocalTime(ref, h.endsAt) : null;
    final totalMs = h.startedAt != null && h.endsAt != null ? h.endsAt! - h.startedAt! : 0;
    final live = h.phase == MatchPhase.aflamPick || h.phase == MatchPhase.aflamAct;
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
            child: deadline == null || totalMs <= 0
                ? Center(
                    child: Icon(LammaIcons.live, color: c.textMuted, size: LammaIconSize.lg),
                  )
                : TimerRing(
                    key: ValueKey(h.endsAt),
                    deadline: deadline,
                    totalMs: totalMs,
                    onExpired: () {},
                    size: 46,
                  ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _Score(
                    team: 0,
                    name: aflamTeamLabel(context, ref, roomId, 0),
                    score: h.red,
                    onStage: live && h.onStage == 0,
                    mine: h.myTeam == 0,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
                  child: Tooltip(
                    message: l10n.aflamTargetOf(h.target),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LammaIcons.target, size: LammaIconSize.sm, color: c.textMuted),
                        Text(
                          '${h.target}',
                          style: LammaType.statSm.copyWith(color: c.textSecondary),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _Score(
                    team: 1,
                    name: aflamTeamLabel(context, ref, roomId, 1),
                    score: h.blue,
                    onStage: live && h.onStage == 1,
                    mine: h.myTeam == 1,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: l10n.moreOptions,
            icon: Icon(LammaIcons.more, color: c.textSecondary),
            onSelected: (v) => switch (v) {
              'quit' => onQuit(),
              'end' => onEndGame?.call(),
              _ => ref.read(provider.notifier).resync(),
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'refresh',
                child: ListTile(
                  leading: const Icon(LammaIcons.sync),
                  title: Text(l10n.refreshMatch),
                ),
              ),
              if (h.canEnd && onEndGame != null)
                PopupMenuItem(
                  value: 'end',
                  child: ListTile(
                    leading: Icon(LammaIcons.close, color: c.wrong),
                    title: Text(l10n.endGame),
                  ),
                ),
              if (!h.over)
                PopupMenuItem(
                  value: 'quit',
                  child: ListTile(
                    leading: Icon(LammaIcons.signOut, color: c.wrong),
                    title: Text(l10n.quitParty),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One side's score. The side on stage is filled in its colour; mine is underlined
/// by a thicker border.
class _Score extends StatelessWidget {
  const _Score({
    required this.team,
    required this.name,
    required this.score,
    required this.onStage,
    required this.mine,
  });

  final int team;
  final String name;
  final int score;
  final bool onStage;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final pane = context.pane(aflamTeamHue(team));
    final ink = onStage ? pane.on : c.textPrimary;
    return Semantics(
      label: '$name: $score',
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: context.motion.structure ? Motion.fast : Duration.zero,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: LammaSpace.xs),
        decoration: ShapeDecoration(
          color: onStage ? pane.top : c.surface,
          shape: StadiumBorder(
            side: BorderSide(color: pane.top, width: mine ? 2.5 : 1),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                name,
                style: LammaType.labelMd.copyWith(color: ink),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: LammaSpace.xs),
            CountUp(
              value: score,
              style: LammaType.statMd.copyWith(color: ink),
              duration: Motion.slow,
            ),
          ],
        ),
      ),
    );
  }
}

/// STARTING: which side goes on stage first, which side I am on, and the count.
class _Starting extends ConsumerWidget {
  const _Starting({required this.matchId, required this.roomId});

  final String matchId;
  final String? roomId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final v = ref.watch(
      matchControllerProvider(matchId).select(
        (s) => (
          first: s.aflam?.firstTeam ?? 0,
          resumed: s.aflam?.resumed ?? false,
          myTeam: s.myTeam,
          spectating: s.spectating,
          endsAt: s.phaseKind == MatchPhase.starting ? s.phase.endsAt : null,
        ),
      ),
    );
    final myTeam = v.myTeam;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const LammaEmoji('🎬', size: 72),
            const SizedBox(height: LammaSpace.md),
            Text(
              l10n.aflamTitle,
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.sm),
            Text(
              v.resumed
                  ? l10n.aflamResumed
                  : l10n.aflamFirstUp(aflamTeamLabel(context, ref, roomId, v.first)),
              style: LammaType.titleLg.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            if (myTeam != null || v.spectating) ...[
              const SizedBox(height: LammaSpace.sm),
              Text(
                myTeam == null
                    ? l10n.spectatingLabel
                    : l10n.aflamYouAreOn(aflamTeamLabel(context, ref, roomId, myTeam)),
                style: LammaType.titleMd.copyWith(
                  color: myTeam == null ? c.textMuted : aflamTeamColor(context, myTeam),
                ),
                textAlign: TextAlign.center,
              ),
            ],
            const SizedBox(height: LammaSpace.lg),
            Text(l10n.startingIn, style: LammaType.titleLg.copyWith(color: c.textSecondary)),
            SecondsLeft(
              deadline: aflamLocalTime(ref, v.endsAt),
              style: LammaType.displayXl.copyWith(color: c.saffronText, fontSize: 72, height: 1.1),
            ),
          ],
        ),
      ),
    );
  }
}
