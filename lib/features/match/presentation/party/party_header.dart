import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/theme/theme.dart';
import '../../../call/presentation/call_widgets.dart';
import '../../../play/hud/play_hud.dart';
import '../../../quiz/data/quiz_repository.dart';
import '../../data/match_controller.dart';
import '../../domain/match_models.dart';
import 'party_format.dart';

/// The top of every party screen: the countdown while one is running, what
/// is being played, and the way out.
class PartyHeader extends ConsumerWidget {
  const PartyHeader({
    required this.matchId,
    required this.onQuit,
    super.key,
    this.onEndGame,
    this.callRoomId,
  });

  final String matchId;
  final VoidCallback onQuit;

  /// Host: stop the game for everyone and go back to the lobby. Null outside a room.
  final VoidCallback? onEndGame;

  /// The room whose call buttons stand where the title was, while there is no height for a
  /// row of their own.
  final String? callRoomId;

  /// The match's own title, or the quiz's from the catalogue when the match
  /// was learned from a snapshot, which names the quiz by id only.
  static String? _quizTitle(WidgetRef ref, String title, String? quizId) {
    if (title.isNotEmpty) return title;
    if (quizId == null) return null;
    return ref.watch(quizDetailProvider(quizId).select((q) => q.value?.card.title));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    final provider = matchControllerProvider(matchId);
    final h = ref.watch(
      provider.select(
        (s) => (
          stage: partyStageOf(s),
          phase: s.phaseKind,
          endsAt: s.endsAt,
          itemMs: s.itemTimeMs,
          voteMs: (s.party?.finale.voteSeconds ?? 15) * 1000,
          betMs: (s.party?.finale.wagerSeconds ?? 20) * 1000,
          quiz: s.started?.quizTitle ?? '',
          quizId: s.started?.quizId,
          finale: s.isFinaleItem,
          level: s.item?.difficulty ?? s.finale?.difficulty,
          over: s.phaseKind.isOver,
          canEnd: s.canEndGame,
        ),
      ),
    );
    // Only phases that end by themselves count down; the rest wait for the host.
    final totalMs = switch (h.stage) {
      PartyStage.answering || PartyStage.waiting when h.phase == MatchPhase.question => h.itemMs,
      PartyStage.vote => h.voteMs,
      PartyStage.stake => h.betMs,
      _ => 0,
    };
    final offset = ref.read(gameSocketProvider)?.clockOffsetMs ?? 0;
    final deadline = totalMs == 0 ? null : h.endsAt?.subtract(Duration(milliseconds: offset));
    final title = switch (h.stage) {
      PartyStage.vote || PartyStage.stake => l10n.finaleTitle,
      PartyStage.stakes => l10n.finalStakes,
      _ when h.finale && h.stage != PartyStage.winner =>
        '${l10n.finaleTitle} · ${difficultyLabel(l10n, h.level)}',
      _ => _quizTitle(ref, h.quiz, h.quizId) ?? l10n.partyMode,
    };
    final callRoom = callRoomId;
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
                : TimerRing(deadline: deadline, totalMs: totalMs, onExpired: () {}, size: 46),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: callRoom != null && callOffered(ref, callRoom)
                ? RepaintBoundary(child: CallBar(roomId: callRoom, compact: true))
                : Text(
                    title,
                    style: LammaType.titleLg.copyWith(color: c.textPrimary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
