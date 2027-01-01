import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../aflam/presentation/aflam_match_view.dart';
import '../../boards/domain/board_models.dart';
import '../../boards/presentation/board_parts.dart' show seatColor;
import '../../boards/presentation/live_board.dart';
import '../../call/presentation/call_widgets.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../games/presentation/game_steps.dart';
import '../../occasions/presentation/occasion_look.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/hud/play_hud.dart';
import '../../play/prompts/covered_picture.dart';
import '../../play/prompts/prompt_view.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../rooms/data/room_controller.dart';
import '../../rooms/presentation/evening_views.dart';
import '../../rooms/presentation/room_dress.dart';
import '../../rooms/presentation/room_player_sheet.dart';
import '../../rooms/presentation/room_reactions_view.dart';
import '../../share/presentation/share_result.dart';
import '../data/match_controller.dart';
import '../domain/match_models.dart';
import 'live_answer_input.dart';
import 'live_pin_views.dart';
import 'match_focus_reporter.dart';
import 'match_widgets.dart';
import 'party/party_format.dart' show matchMediaUrl, matchPreload, placeOf;
import 'party/party_match_view.dart';
import 'teams/teams_match_view.dart';
import 'winner_show.dart';

export 'match_widgets.dart' show HostBubble, showToastShort;

/// The synchronized match. A party has its own screens ([PartyMatchView]) and
/// so have Aflam ([AflamMatchView]) and Teams ([TeamsMatchView]); every other mode plays
/// on the shared ones below.
class LiveMatchScreen extends ConsumerWidget {
  const LiveMatchScreen({
    required this.matchId,
    super.key,
    this.roomId,
    this.showdown = false,
    this.party = false,
    this.aflam = false,
  });

  final String matchId;
  final String? roomId;
  final bool showdown;

  /// The lobby already knows it started a party, so the party screens open
  /// at once instead of after the match's rules arrive.
  final bool party;

  /// The same for Aflam, which has no quiz to wait for.
  final bool aflam;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isParty = party || ref.watch(matchControllerProvider(matchId).select((s) => s.isParty));
    final isAflam = aflam || ref.watch(matchControllerProvider(matchId).select((s) => s.isAflam));
    final isTeams = ref.watch(matchControllerProvider(matchId).select((s) => s.isTeams));
    // A 1v1 has no lobby under it, so the match itself holds the room: without a listener the
    // room controller goes, and a dropped connection never comes back to the questions.
    if (roomId case final id?) ref.listen(roomControllerProvider(id), (_, _) {});
    // The host ended the game: back to the room's lobby, still in the room.
    ref.listen(matchControllerProvider(matchId).select((s) => s.endedByHost), (_, ended) {
      if (ended && roomId != null && context.mounted && context.canPop()) {
        context.pop(MatchExit.endedByHost);
      }
    });
    final match = MatchFocusReporter(
      matchId: matchId,
      child: MatchSoundtrack(
        matchId: matchId,
        child: isAflam
            ? AflamMatchView(matchId: matchId, roomId: roomId)
            : isParty
            ? PartyMatchView(matchId: matchId, roomId: roomId)
            : isTeams
            ? TeamsMatchView(matchId: matchId, roomId: roomId)
            : _ClassicMatch(matchId: matchId, roomId: roomId, showdown: showdown),
      ),
    );
    final room = roomId;
    if (room == null) return match;
    return RoomDressScope(
      roomId: room,
      child: ReactionLayer(
        roomId: room,
        child: WinnerShow(matchId: matchId, roomId: room, child: match),
      ),
    );
  }
}

/// Phases from the server, local countdown from `endsAt`, one answer per
/// item, host bubble, reveal, leaderboard, podium.
class _ClassicMatch extends ConsumerWidget {
  const _ClassicMatch({required this.matchId, required this.roomId, required this.showdown});

  final String matchId;
  final String? roomId;
  final bool showdown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final m = ref.watch(matchControllerProvider(matchId));
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id ?? ''));
    final notifier = ref.read(matchControllerProvider(matchId).notifier);
    final socket = ref.read(gameSocketProvider);
    final offset = socket?.clockOffsetMs ?? 0;
    final deadline = m.endsAt?.subtract(Duration(milliseconds: offset));
    final lang = m.started?.quiz['lang'] as String? ?? ref.watch(localeControllerProvider).wire;
    final isOver = m.phaseKind.isOver;
    final onBoard = m.phaseKind == MatchPhase.boardPlay || m.phaseKind == MatchPhase.boardResult;
    final room = roomId;
    final atPodium = m.phaseKind == MatchPhase.podium || m.phaseKind == MatchPhase.ended;
    // One of the games of a night: what follows it is the night's to say.
    final inEvening =
        room != null &&
        ref.watch(roomControllerProvider(room).select((r) => r.evening?.holds(matchId) ?? false));
    // A game on a board is played again and again: the way to the next one stays in reach.
    final boardOver = room != null && m.isBoard && atPodium;
    return PopScope(
      canPop: isOver,
      child: LammaScaffold(
        accent: showdown ? c.coral : c.saffron,
        bottom: inEvening && atPodium
            ? EveningBar(roomId: room, onBack: () => context.pop())
            : boardOver
            ? MatchOverBar(
                isHost: ref.watch(roomControllerProvider(room).select((r) => r.iAmHost)),
                onPlayAgain: () => context.pop(MatchExit.again),
                onBack: () => context.pop(),
              )
            : null,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              // With the keyboard up the question keeps the room.
              final tight = keyboardLeavesLittle(context, box);
              return Column(
                children: [
                  _PhaseBar(
                    m: m,
                    deadline: deadline,
                    onLeave: isOver ? () => context.pop() : null,
                    onEndGame: roomId != null && !showdown && m.canEndGame
                        ? () => confirmEndGame(context, ref, matchId)
                        : null,
                    onResync: notifier.resync,
                  ),
                  if (!tight)
                    _PlayersStrip(
                      standings: m.standings,
                      myId: myId,
                      eliminated: m.eliminated,
                      // Who found what is told by colour on these two boards.
                      seats:
                          onBoard &&
                              (m.board?.kind == BoardKind.differences ||
                                  m.board?.kind == BoardKind.memory)
                          ? boardSeats(m.standings)
                          : const [],
                    ),
                  if (roomId != null && !tight)
                    VideoStrip(
                      roomId: roomId!,
                      compact: m.phaseKind == MatchPhase.question || onBoard,
                      onParticipantTap: (id) =>
                          showRoomPlayerSheet(context, ref, roomId: roomId!, userId: id),
                    ),
                  if (m.hostLine != null && !tight)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        LammaSpace.md,
                        LammaSpace.xs,
                        LammaSpace.md,
                        0,
                      ),
                      child: HostBubble(
                        text: m.hostLine!.text,
                        mood: HostBubble.moodOf(m.hostLine?.mood),
                        key: ValueKey(m.hostLineSeq),
                      ),
                    ),
                  Expanded(
                    child: Directionality(
                      textDirection: AppLocale.directionFor(lang),
                      child: AnimatedSwitcher(
                        duration: Motion.enter,
                        child: _PhaseBody(
                          // A board stays where it is from one round to the next.
                          key: onBoard
                              ? const ValueKey('board')
                              : ValueKey('${m.phaseKind}-${m.phase.itemIdx}'),
                          matchId: matchId,
                          m: m,
                          myId: myId,
                          showdown: showdown,
                          roomId: roomId,
                          inEvening: inEvening,
                          deadline: deadline,
                          onAnswer: (payload) async {
                            final status = await notifier.answer(payload);
                            if (status == 'accepted') {
                              ref.read(hapticsProvider).correct();
                            } else if (status == 'beaten' || status == 'late') {
                              ref.read(hapticsProvider).wrong();
                              if (context.mounted) {
                                showToastShort(
                                  context,
                                  status == 'beaten' ? l10n.beatenToIt : l10n.timeUp,
                                );
                              }
                            }
                          },
                          onBuzz: () async {
                            final s = await notifier.buzz();
                            unawaited(ref.read(sfxServiceProvider).play(Sfx.buzz));
                            if (s == 'won') ref.read(hapticsProvider).heavy();
                          },
                          onWager: (points) => notifier.placeWager(points),
                          onLeave: () => context.pop(),
                        ),
                      ),
                    ),
                  ),
                  if (roomId != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
                      child: RepaintBoundary(child: RoomBar(roomId: roomId!)),
                    ),
                  if (m.spectating && !isOver)
                    Padding(
                      padding: const EdgeInsets.all(LammaSpace.sm),
                      child: Text(
                        l10n.spectatingLabel,
                        style: LammaType.labelLg.copyWith(color: c.textMuted),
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

bool _ruleOn(Map<String, dynamic>? rules, String key) {
  final rule = rules?[key];
  return rule is Map && rule['enabled'] == true;
}

class _PhaseBar extends StatelessWidget {
  const _PhaseBar({
    required this.m,
    required this.deadline,
    required this.onLeave,
    required this.onResync,
    this.onEndGame,
  });

  final LiveMatchState m;
  final DateTime? deadline;
  final VoidCallback? onLeave;
  final VoidCallback onResync;

  /// Host, while the match runs: stop it and take the room back to the lobby.
  final VoidCallback? onEndGame;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final board = m.board;
    // A board game goes on until somebody has the points, or the photos or the pairs run out.
    final (done, total) = switch (board?.kind) {
      null => ((m.phase.itemIdx + 1).clamp(0, m.itemCount), m.itemCount),
      BoardKind.quickEye => (board!.scores.values.fold(0, (a, b) => a > b ? a : b), board.target),
      BoardKind.differences => ((board!.round + 1).clamp(0, board.photos), board.photos),
      BoardKind.draw => ((board!.round + 1).clamp(0, board.turns), board.turns),
      BoardKind.memory => (
        board!.table.where((c) => c.takenBy != null).length ~/ 2,
        board.table.isEmpty ? board.target : board.table.length ~/ 2,
      ),
    };
    final ticking = m.phaseKind == MatchPhase.question || m.phaseKind == MatchPhase.boardPlay;
    final totalMs = switch (m.phaseKind) {
      MatchPhase.question || MatchPhase.boardPlay => m.itemTimeMs,
      MatchPhase.starting => 8000,
      MatchPhase.roundIntro => 3000,
      MatchPhase.reveal => 4000,
      MatchPhase.leaderboard => 5000,
      MatchPhase.podium => 15000,
      _ => 1000,
    };
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        LammaSpace.sm,
        LammaSpace.xs,
        LammaSpace.md,
        LammaSpace.xs,
      ),
      child: Row(
        children: [
          if (onLeave == null && onEndGame != null)
            IconButton(
              tooltip: context.l10n.endGame,
              onPressed: onEndGame,
              icon: Icon(LammaIcons.close, color: c.textSecondary),
            )
          else
            IconButton(
              onPressed: onLeave,
              icon: Icon(
                onLeave == null ? LammaIcons.live : LammaIcons.close,
                color: c.textSecondary,
              ),
            ),
          // Between two boards there is nothing to count: the place is kept, without the ring.
          Opacity(
            opacity: board != null && !ticking ? 0 : 1,
            child: TimerRing(
              deadline: ticking ? deadline : null,
              totalMs: totalMs,
              onExpired: () {},
              size: 50,
            ),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: ProgressPill(done: done, total: total),
          ),
          const SizedBox(width: LammaSpace.md),
          if (m.phaseKind == MatchPhase.question) ...[
            const LammaEmoji('✋', size: LammaIconSize.sm),
            const SizedBox(width: LammaSpace.xs),
            Text(
              '${m.answered}/${m.total}',
              style: LammaType.statMd.copyWith(color: c.textSecondary),
              textDirection: TextDirection.ltr,
            ),
          ],
          IconButton(
            onPressed: onResync,
            icon: Icon(LammaIcons.sync, color: c.textMuted, size: LammaIconSize.md),
          ),
        ],
      ),
    );
  }
}

class _PlayersStrip extends StatelessWidget {
  const _PlayersStrip({
    required this.standings,
    required this.myId,
    required this.eliminated,
    this.seats = const [],
  });

  final List<Standing> standings;
  final String myId;
  final Set<String> eliminated;

  /// In a game where a player has a colour on the board, who sits where.
  final List<String> seats;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sorted = List<Standing>.of(standings)..sort((a, b) => b.score.compareTo(a.score));
    return SizedBox(
      height: 72,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
        itemCount: sorted.length,
        separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.sm),
        itemBuilder: (context, i) {
          final s = sorted[i];
          final me = s.userId == myId;
          final out = eliminated.contains(s.userId);
          return Opacity(
            opacity: out ? 0.4 : 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: ShapeDecoration(
                color: me ? c.saffron.withValues(alpha: 0.15) : c.surface,
                shape: StadiumBorder(side: BorderSide(color: me ? c.saffron : c.outline)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: seats.isEmpty ? null : const EdgeInsets.all(2),
                    decoration: seats.isEmpty
                        ? null
                        : BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: seatColor(context, seats.indexOf(s.userId)),
                              width: 3,
                            ),
                          ),
                    child: UserAvatar(
                      userId: s.userId,
                      name: s.name,
                      imageUrl: s.avatarUrl,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: LammaType.labelSm.copyWith(color: c.textSecondary),
                        maxLines: 1,
                      ),
                      CountUp(
                        value: s.score,
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                        duration: Motion.slow,
                      ),
                    ],
                  ),
                  if (s.streak >= 3)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(start: LammaSpace.xs),
                      child: LammaEmoji('🐈', size: LammaIconSize.xs),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PhaseBody extends ConsumerWidget {
  const _PhaseBody({
    required this.matchId,
    required this.m,
    required this.myId,
    required this.showdown,
    required this.deadline,
    required this.onAnswer,
    required this.onBuzz,
    required this.onWager,
    required this.onLeave,
    super.key,
    this.roomId,
    this.inEvening = false,
  });

  final String matchId;
  final String? roomId;

  /// One of the four games of a night.
  final bool inEvening;
  final LiveMatchState m;
  final String myId;
  final bool showdown;
  final DateTime? deadline;
  final Future<void> Function(AnswerPayload) onAnswer;
  final VoidCallback onBuzz;
  final Future<bool> Function(int) onWager;
  final VoidCallback onLeave;

  /// «الصورة المستخبية»: the picture lifts its cover while the question runs.
  bool get _covered =>
      m.rules?['pictureCover'] == 'tiles' && m.item?.item.prompt.kind == PromptKind.image;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    switch (m.phaseKind) {
      case MatchPhase.starting:
        if (showdown && m.standings.length == 2) {
          return _VersusIntro(standings: m.standings, myId: myId, deadline: deadline);
        }
        final game = GameKey.of(m.started?.modeSlug ?? m.board?.kind.wire);
        // Nobody chose this game or read its page: it says how it is played while it counts down.
        if (inEvening && game != null) {
          return ListView(
            padding: const EdgeInsets.all(LammaSpace.gutter),
            children: [
              _Countdown(deadline: deadline, title: game.title(l10n), mascot: 72),
              const SizedBox(height: LammaSpace.lg),
              GameSteps(game: game, room: true, roundSize: m.itemCount, sayLength: false),
            ],
          );
        }
        return Column(
          children: [
            Expanded(
              child: _Countdown(
                deadline: deadline,
                title: m.isBoard ? game?.title(l10n) ?? '' : m.started?.quizTitle ?? '',
              ),
            ),
            if (DifficultyLevel.tryParse(m.difficulty) case final DifficultyLevel level)
              Padding(
                padding: const EdgeInsets.only(bottom: LammaSpace.lg),
                child: DifficultyBadge(level: level),
              ),
          ],
        );
      case MatchPhase.roundIntro:
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PopIn(
                child: Text(
                  '${(m.phase.itemIdx) + 1} / ${m.itemCount}',
                  style: LammaType.displayXl.copyWith(color: c.saffronText),
                  textDirection: TextDirection.ltr,
                ),
              ),
              const SizedBox(height: LammaSpace.md),
              if (m.item != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
                  child: _covered
                      // Before the clock starts every tile is down.
                      ? CoveredPicture(
                          url: matchMediaUrl(m.item, m.item!.item.prompt.mediaId),
                          seed: m.item!.item.id,
                          shownAt: null,
                          total: Duration.zero,
                        )
                      : PromptView(
                          prompt: m.item!.item.prompt,
                          mediaUrl: matchMediaUrl(m.item, m.item!.item.prompt.mediaId),
                          mediaCredit: matchPreload(
                            m.item,
                            m.item!.item.prompt.mediaId,
                          )?.attribution,
                        ),
                ),
              if (_ruleOn(m.rules, 'wager') && m.wager == null) ...[
                const SizedBox(height: LammaSpace.lg),
                _ArtButton(emoji: '🎰', expand: false, onPressed: () => _wager(context, ref)),
              ],
            ],
          ),
        );
      case MatchPhase.question:
      case MatchPhase.locked:
        final item = m.item;
        if (item == null) return const Center(child: CircularProgressIndicator());
        final locked = m.phaseKind == MatchPhase.locked;
        final buzzer = _ruleOn(m.rules, 'buzzer');
        final canAct = m.canAnswer && !locked && (!buzzer || m.buzzWinnerId == myId);
        if (isPinItem(item)) {
          return LivePinQuestion(
            item: item,
            m: m,
            canAct: canAct,
            onAnswer: onAnswer,
            onPending: ref.read(matchControllerProvider(matchId).notifier).setPending,
          );
        }
        return ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            PopIn(
              child: _covered
                  // It stays covered for a player who has answered: the others may see it.
                  ? CoveredPicture(
                      url: matchMediaUrl(item, item.item.prompt.mediaId),
                      seed: item.item.id,
                      shownAt: deadline?.subtract(Duration(milliseconds: m.itemTimeMs)),
                      total: Duration(milliseconds: m.itemTimeMs),
                    )
                  : PromptView(
                      prompt: item.item.prompt,
                      mediaUrl: matchMediaUrl(item, item.item.prompt.mediaId),
                      mediaCredit: matchPreload(item, item.item.prompt.mediaId)?.attribution,
                    ),
            ),
            const SizedBox(height: LammaSpace.lg),
            if (buzzer && m.buzzWinnerId == null && !m.spectating)
              _ArtButton(emoji: '🔔', onPressed: onBuzz)
            else
              Opacity(
                opacity: canAct ? 1 : 0.6,
                child: IgnorePointer(
                  ignoring: !canAct,
                  child: LiveAnswerInput(
                    key: ValueKey('input-${item.itemIdx}'),
                    item: item,
                    matchId: matchId,
                    answered: m.myAnswer != null,
                    typing: m.typedAnswers,
                    onAnswer: onAnswer,
                    onPending: ref.read(matchControllerProvider(matchId).notifier).setPending,
                  ),
                ),
              ),
            if (m.lostToLeaving && m.myAnswer == null) ...[
              const SizedBox(height: LammaSpace.md),
              LeftAppLine(text: context.l10n.leftAppLiveLost),
            ],
            if (m.myAnswer != null) ...[
              const SizedBox(height: LammaSpace.md),
              Center(
                child: m.answerStatus == 'accepted'
                    ? Icon(LammaIcons.checkCircle, size: LammaIconSize.lg, color: c.correct)
                    : Text(
                        m.answerStatus ?? '…',
                        style: LammaType.titleMd.copyWith(color: c.textSecondary),
                      ),
              ),
            ],
            if (locked) const Center(child: LammaEmoji('🔒', size: 38)),
          ],
        );
      case MatchPhase.reveal:
        final r = m.reveal;
        final item = m.item;
        if (item != null && isPinItem(item)) return LivePinReveal(item: item, m: m, myId: myId);
        final mine = r?.forUser(myId);
        final revealText =
            r?.correct?.text ??
            _optionText(item, r?.correct?.optionId) ??
            r?.correct?.value?.toString() ??
            r?.correct?.regionId ??
            r?.correct?.emoji ??
            r?.correct?.pointText ??
            '';
        return ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            if (item != null && _covered)
              CoveredPicture(
                url: matchMediaUrl(item, item.item.prompt.mediaId),
                seed: item.item.id,
                shownAt: null,
                total: Duration.zero,
                uncovered: true,
                credit: matchPreload(item, item.item.prompt.mediaId)?.attribution,
              )
            else if (item != null)
              PromptView(
                prompt: item.item.prompt,
                compact: true,
                mediaUrl: matchMediaUrl(item, item.item.prompt.mediaId),
                mediaCredit: matchPreload(item, item.item.prompt.mediaId)?.attribution,
              ),
            const SizedBox(height: LammaSpace.md),
            // Slides in rather than scaling: a glow repainted every frame drops frames.
            StaggerIn(
              index: 0,
              child: RepaintBoundary(
                child: GlowCard(
                  glow: GlowLevel.card,
                  accent: c.correct,
                  child: Row(
                    children: [
                      const LammaEmoji('🎯', size: LammaIconSize.xl),
                      const SizedBox(width: LammaSpace.sm + 2),
                      Expanded(
                        child: Text(
                          revealText,
                          style: LammaType.displaySm.copyWith(color: c.correct),
                        ),
                      ),
                      if (mine != null)
                        Text(
                          mine.isCorrect ? '+${mine.points}' : '✗',
                          style: LammaType.displaySm.copyWith(
                            color: mine.isCorrect ? c.saffronText : c.wrong,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (r?.explanation != null && r!.explanation!.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.sm),
              Text(r.explanation!, style: LammaType.bodyMd.copyWith(color: c.textSecondary)),
            ],
            const SizedBox(height: LammaSpace.md),
            Wrap(
              spacing: LammaSpace.sm - 2,
              runSpacing: LammaSpace.sm - 2,
              children: [
                for (final (i, p) in (r?.perPlayer ?? const <PlayerReveal>[]).indexed)
                  StaggerIn(
                    index: i,
                    horizontal: true,
                    child: Chip(
                      avatar: Icon(
                        p.isCorrect ? LammaIcons.checkCircle : LammaIcons.cancelCircle,
                        size: LammaIconSize.md,
                        color: p.isCorrect ? c.correct : c.wrong,
                      ),
                      label: Text(
                        '${m.standingOf(p.userId)?.name ?? ''} ${p.isCorrect ? '+${p.points}' : ''}',
                        textDirection: TextDirection.ltr,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        );
      case MatchPhase.leaderboard:
        return _StandingsList(standings: m.standings, myId: myId);
      case MatchPhase.finaleVote:
      case MatchPhase.finaleWager:
        return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
      case MatchPhase.podium:
      case MatchPhase.ended:
        final sorted = List<Standing>.of(m.podium?.standings ?? m.standings)
          ..sort((a, b) => b.score.compareTo(a.score));
        final awards = m.podium?.awards ?? const <MatchAward>[];
        if (inEvening) return _EveningPodium(roomId: roomId!, myId: myId, m: m, game: sorted);
        return ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            RoomOccasionBanner(roomId: roomId),
            if (sorted.isNotEmpty)
              _Podium(top: sorted.take(3).toList(), myId: myId, xp: m.podium?.xp[myId]),
            if (sorted.isNotEmpty) ...[
              const SizedBox(height: LammaSpace.md),
              ShareMatchButton(matchId: matchId, roomId: roomId),
            ],
            if (sorted.length > 3) ...[
              const SizedBox(height: LammaSpace.md),
              _StandingsList(standings: sorted, myId: myId, shrink: true, from: 3),
            ],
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
                      PopIn(child: MatchAwardRow(award: a)),
                    ],
                  ],
                ),
              ),
            ],
            if (m.recap != null) ...[
              const SizedBox(height: LammaSpace.md),
              GlowCard(
                child: Text(
                  m.recap!['recap']?.toString() ?? '',
                  style: LammaType.bodyMd.copyWith(color: c.textPrimary),
                ),
              ),
            ],
            // A board game in a room has its own two ways on, under the page.
            if (!m.isBoard || roomId == null) ...[
              const SizedBox(height: LammaSpace.lg),
              LammaButton(label: l10n.ok, onPressed: onLeave),
            ],
          ],
        );
      case MatchPhase.paused:
        return const Center(child: LammaEmoji('⏸', size: 52));
      case MatchPhase.aborted:
        return Center(
          child: LammaButton(label: l10n.ok, expand: false, onPressed: onLeave),
        );
      case MatchPhase.boardPlay:
      case MatchPhase.boardResult:
        return LiveBoard(matchId: matchId, m: m, myId: myId, endsAt: deadline);
      // Aflam plays on its own screens; these wait here only until its rules arrive.
      case MatchPhase.aflamPick:
      case MatchPhase.aflamAct:
      case MatchPhase.aflamResult:
      case MatchPhase.unknown:
        return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
    }
  }

  Future<void> _wager(BuildContext context, WidgetRef ref) async {
    final w = m.rules?['wager'] as Map<String, dynamic>? ?? const {};
    final min = (w['min'] as num?)?.toInt() ?? 0;
    final max = (w['max'] as num?)?.toInt() ?? 1000;
    final score = m.standingOf(myId)?.score ?? 0;
    final hi = max < (score > min ? score : min) ? max : (score > min ? score : min);
    final bet = await showWagerSheet(context, min: min, max: hi, score: score);
    if (bet != null) await onWager(bet);
  }

  static String? _optionText(MatchItem? item, String? optionId) {
    if (item == null || optionId == null) return null;
    for (final o in item.item.input.options ?? const <Option>[]) {
      if (o.id == optionId) return o.text;
    }
    return null;
  }
}

/// The end of one game of a night: who won it, then the night's own table. Once the night is
/// over its winner takes the steps, and the last game's places are in the table.
class _EveningPodium extends ConsumerWidget {
  const _EveningPodium({
    required this.roomId,
    required this.myId,
    required this.m,
    required this.game,
  });

  final String roomId;
  final String myId;
  final LiveMatchState m;
  final List<Standing> game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final evening = ref.watch(roomControllerProvider(roomId).select((r) => r.evening));
    final over = (evening?.isOver ?? false) && evening!.winners.isNotEmpty;
    final top = over
        ? [
            for (final r in evening.table.take(3))
              Standing(userId: r.userId, name: r.name, avatarUrl: r.avatarUrl, score: r.points),
          ]
        : game.take(3).toList();
    return ListView(
      padding: const EdgeInsets.all(LammaSpace.gutter),
      children: [
        RoomOccasionBanner(roomId: roomId),
        if (over) ...[
          Text(
            evening.winners.length > 1 ? l10n.eveningWinners : l10n.eveningWinner,
            style: LammaType.displaySm.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.sm),
        ],
        if (top.isNotEmpty)
          _Podium(key: ValueKey('steps-$over'), top: top, myId: myId, xp: m.podium?.xp[myId]),
        if (over) ...[const SizedBox(height: LammaSpace.md), ShareEveningButton(roomId: roomId)],
        const SizedBox(height: LammaSpace.md),
        EveningCard(roomId: roomId),
      ],
    );
  }
}

class _StandingsList extends StatelessWidget {
  const _StandingsList({
    required this.standings,
    required this.myId,
    this.shrink = false,
    this.from = 0,
  });

  final List<Standing> standings;
  final String myId;
  final bool shrink;

  /// Rows before this rank are shown elsewhere (the podium).
  final int from;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sorted = List<Standing>.of(standings)..sort((a, b) => b.score.compareTo(a.score));
    return ListView(
      shrinkWrap: shrink,
      physics: shrink ? const NeverScrollableScrollPhysics() : null,
      padding: shrink ? EdgeInsets.zero : const EdgeInsets.all(LammaSpace.gutter),
      children: [
        for (final (i, s) in sorted.indexed.skip(from))
          StaggerIn(
            index: i,
            child: Padding(
              padding: const EdgeInsets.only(bottom: LammaSpace.sm - 2),
              child: GlowCard(
                glow: s.userId == myId ? GlowLevel.soft : GlowLevel.none,
                padding: const EdgeInsets.symmetric(
                  horizontal: LammaSpace.md,
                  vertical: LammaSpace.sm,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 28,
                      child: Text(
                        // The same score is the same place.
                        '${placeOf(sorted, s)}',
                        style: LammaType.titleLg.copyWith(color: c.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Text(s.name, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                    ),
                    if (s.streak >= 3)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(end: LammaSpace.xs),
                        child: LammaEmoji('🐈', size: LammaIconSize.md),
                      ),
                    CountUp(
                      value: s.score,
                      style: LammaType.displaySm.copyWith(color: c.textPrimary),
                      duration: Motion.slow,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Countdown extends StatelessWidget {
  const _Countdown({required this.deadline, required this.title, this.mascot = 110});

  final DateTime? deadline;
  final String title;
  final double mascot;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Mascot(size: mascot, mood: MascotMood.celebrate),
          const SizedBox(height: LammaSpace.md),
          Text(
            title,
            style: LammaType.displaySm.copyWith(color: c.textPrimary),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.md),
          TimerRing(deadline: deadline, totalMs: 3000, onExpired: () {}, size: 90),
        ],
      ),
    );
  }
}

class _VersusIntro extends StatelessWidget {
  const _VersusIntro({required this.standings, required this.myId, required this.deadline});

  final List<Standing> standings;
  final String myId;
  final DateTime? deadline;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final me = standings.firstWhere((s) => s.userId == myId, orElse: () => standings.first);
    final other = standings.firstWhere((s) => s.userId != myId, orElse: () => standings.last);
    Widget card(Standing s, int index, bool left) => StaggerIn(
      index: index,
      horizontal: true,
      slide: left ? -0.5 : 0.5,
      child: GlowCard(
        borderSide: BorderSide(color: left ? c.saffron : c.coral, width: 2),
        child: Column(
          children: [
            UserAvatar(userId: s.userId, name: s.name, imageUrl: s.avatarUrl, size: 64),
            const SizedBox(height: LammaSpace.sm),
            Text(
              s.name,
              style: LammaType.titleLg.copyWith(color: c.textPrimary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(LammaSpace.gutter),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: card(me, 0, true)),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: LammaSpace.md),
                  child: PopIn(
                    delay: Duration(milliseconds: 400),
                    child: LammaEmoji('⚔', size: 52),
                  ),
                ),
                Expanded(child: card(other, 1, false)),
              ],
            ),
            const SizedBox(height: LammaSpace.xl),
            TimerRing(deadline: deadline, totalMs: 8000, onExpired: () {}, size: 80),
          ],
        ),
      ),
    );
  }
}

/// A button whose face is a picture, for the actions that have no wording yet.
class _ArtButton extends StatelessWidget {
  const _ArtButton({required this.emoji, required this.onPressed, this.expand = true});

  final String emoji;
  final VoidCallback? onPressed;
  final bool expand;

  @override
  Widget build(BuildContext context) => Semantics(
    label: emoji,
    child: LammaButton(
      label: '',
      // LammaButton keeps a gap between icon and label; the same inset before the picture
      // centres it on the face.
      icon: Padding(
        padding: const EdgeInsetsDirectional.only(start: 10),
        child: LammaEmoji(emoji, size: LammaIconSize.lg),
      ),
      expand: expand,
      onPressed: onPressed,
    ),
  );
}

/// The closing pane: up to three winners on their steps, a medal over each, and what the
/// viewer earned.
class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.myId, super.key, this.xp});

  /// Best first; one to three players.
  final List<Standing> top;
  final String myId;
  final int? xp;

  static const PaneHue _hue = PaneHue.night;
  static const List<double> _steps = [84, 60, 44];
  static const List<int> _delays = [500, 250, 0];

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    Widget place(int at) {
      final s = top[at];
      // The same score is the same step and the same medal.
      final rank = placeOf(top, s) - 1;
      final first = rank == 0;
      return Expanded(
        child: PopIn(
          delay: Duration(milliseconds: _delays[at]),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LammaEmoji(const ['🥇', '🥈', '🥉'][rank], size: first ? 48 : 36),
              const SizedBox(height: LammaSpace.xs),
              UserAvatar(
                userId: s.userId,
                name: s.name,
                imageUrl: s.avatarUrl,
                size: first ? 60 : 48,
              ),
              const SizedBox(height: LammaSpace.xs),
              Text(
                s.name,
                style: LammaType.labelLg.copyWith(color: s.userId == myId ? pane.glow : pane.on),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                '${s.score}',
                style: LammaType.statMd.copyWith(color: pane.onMuted),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(height: LammaSpace.sm),
              Container(
                height: _steps[rank],
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: pane.onFaint,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(LammaRadius.sm)),
                ),
                child: Text(
                  '${rank + 1}',
                  style: LammaType.statLg.copyWith(color: pane.on),
                  textDirection: TextDirection.ltr,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // The winner stands in the middle, second before and third after.
    final order = switch (top.length) {
      1 => const [0],
      2 => const [1, 0],
      _ => const [1, 0, 2],
    };
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      glowAt: const Alignment(0, -0.4),
      padding: const EdgeInsetsDirectional.fromSTEB(LammaSpace.lg, LammaSpace.lg, LammaSpace.lg, 0),
      child: Column(
        children: [
          if (xp != null) ...[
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
            const SizedBox(height: LammaSpace.md),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, rank) in order.indexed) ...[
                if (i > 0) const SizedBox(width: LammaSpace.sm),
                place(rank),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
