import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/media/media_url.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../call/presentation/call_widgets.dart';
import '../../play/domain/answer_payload.dart';
import '../../play/hud/play_hud.dart';
import '../../play/inputs/discrete_inputs.dart';
import '../../play/prompts/prompt_view.dart';
import '../../play/renderers/globe_quiz_board.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../data/match_controller.dart';
import '../domain/match_models.dart';
import 'party_widgets.dart';

/// The synchronized match: phases from the server, local countdown from
/// `endsAt`, one answer per item, host bubble, reveal, leaderboard, podium.
class LiveMatchScreen extends ConsumerStatefulWidget {
  const LiveMatchScreen({required this.matchId, super.key, this.roomId, this.showdown = false});

  final String matchId;
  final String? roomId;
  final bool showdown;

  @override
  ConsumerState<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends ConsumerState<LiveMatchScreen> {
  final _voice = AudioPlayer();
  int _spokenSeq = 0;
  MatchPhase? _lastPhase;

  @override
  void dispose() {
    _voice.dispose();
    super.dispose();
  }

  void _onPhase(MatchPhase phase) {
    if (phase == _lastPhase) return;
    _lastPhase = phase;
    final sfx = ref.read(sfxServiceProvider);
    switch (phase) {
      case MatchPhase.question:
        sfx.play(Sfx.go, volume: 0.5);
      case MatchPhase.reveal:
        sfx.play(Sfx.reveal);
      case MatchPhase.finaleVote:
        sfx.play(Sfx.hint);
      case MatchPhase.finaleWager:
        sfx.play(Sfx.coin);
      case MatchPhase.podium:
        sfx.play(Sfx.podium);
        ref.read(hapticsProvider).heavy();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ConfettiBurst.show(context);
        });
      default:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final m = ref.watch(matchControllerProvider(widget.matchId));
    final myId = ref.watch(authControllerProvider.select((s) => s.user?.id ?? ''));
    final notifier = ref.read(matchControllerProvider(widget.matchId).notifier);
    final socket = ref.read(gameSocketProvider);
    _onPhase(m.phaseKind);
    ref.listen(matchControllerProvider(widget.matchId).select((s) => s.correctionSeq), (_, _) {
      final s = ref.read(matchControllerProvider(widget.matchId));
      if (s.isHost || s.lastCorrectedUserId == null) return;
      final name = s.standingOf(s.lastCorrectedUserId!)?.name ?? '';
      showToastShort(context, l10n.verdictChanged(name));
    });
    if (m.hostLine?.audioUrl != null && m.hostLineSeq != _spokenSeq) {
      _spokenSeq = m.hostLineSeq;
      _voice
          .setUrl(resolveMediaUrl(m.hostLine!.audioUrl)!)
          .then((_) => _voice.play())
          .catchError((_) {});
    }
    final offset = socket?.clockOffsetMs ?? 0;
    final deadline = m.endsAt?.subtract(Duration(milliseconds: offset));
    final lang = m.started?.quiz['lang'] as String? ?? ref.watch(localeControllerProvider).wire;
    final isOver = m.phaseKind.isOver;
    final mood = switch (m.hostLine?.mood) {
      'correct' || 'streak' || 'podium' => MascotMood.celebrate,
      'wrong' || 'last_place' => MascotMood.sad,
      'nobody' => MascotMood.thinking,
      _ => MascotMood.happy,
    };
    return PopScope(
      canPop: isOver,
      child: LammaScaffold(
        accent: widget.showdown ? c.coral : c.saffron,
        body: SafeArea(
          child: Column(
            children: [
              _PhaseBar(
                m: m,
                deadline: deadline,
                onLeave: isOver ? () => context.pop() : null,
                onResync: notifier.resync,
              ),
              _PlayersStrip(
                standings: m.standings,
                myId: myId,
                eliminated: m.eliminated,
                answered: m.answered,
              ),
              if (widget.roomId != null)
                VideoStrip(roomId: widget.roomId!, compact: m.phaseKind == MatchPhase.question),
              if (m.hostLine != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    LammaSpace.md,
                    LammaSpace.xs,
                    LammaSpace.md,
                    0,
                  ),
                  child: HostBubble(
                    text: m.hostLine!.text,
                    mood: mood,
                    key: ValueKey(m.hostLineSeq),
                  ),
                ),
              Expanded(
                child: Directionality(
                  textDirection: AppLocale.directionFor(lang),
                  child: AnimatedSwitcher(
                    duration: Motion.enter,
                    child: _PhaseBody(
                      key: ValueKey('${m.phaseKind}-${m.phase.itemIdx}'),
                      m: m,
                      myId: myId,
                      showdown: widget.showdown,
                      deadline: deadline,
                      onAnswer: (payload) async {
                        final status = await notifier.answer(payload);
                        if (status == 'accepted') {
                          ref.read(hapticsProvider).correct();
                        } else if (status == 'beaten' || status == 'late') {
                          ref.read(hapticsProvider).wrong();
                          if (context.mounted) {
                            showToastShort(context, status == 'beaten' ? 'سبقك!' : '⏰');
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
                      onPick: notifier.pick,
                      onNext: () async {
                        final err = await notifier.next();
                        if (err != null && context.mounted) showToastShort(context, err.message);
                      },
                      onOverride: (userId, isCorrect) async {
                        final err = await notifier.overrideVerdict(userId, isCorrect);
                        if (err != null && context.mounted) showToastShort(context, err.message);
                      },
                      onVote: notifier.vote,
                      onFinaleWager: notifier.finaleWager,
                    ),
                  ),
                ),
              ),
              if (widget.roomId != null && !isOver)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
                  child: CallBar(roomId: widget.roomId!),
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
          ),
        ),
      ),
    );
  }
}

void showToastShort(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: EmojiText(text), duration: const Duration(milliseconds: 900)));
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
  });

  final LiveMatchState m;
  final DateTime? deadline;
  final VoidCallback? onLeave;
  final VoidCallback onResync;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final idx = m.phase.itemIdx;
    final total = m.itemCount;
    final l10n = context.l10n;
    final party = m.party;
    final totalMs = switch (m.phaseKind) {
      MatchPhase.question => m.itemTimeMs,
      MatchPhase.starting => 8000,
      MatchPhase.roundIntro => 3000,
      MatchPhase.reveal => party == null ? 4000 : party.reviewSeconds * 1000,
      MatchPhase.leaderboard => party == null ? 5000 : party.reviewSeconds * 1000,
      MatchPhase.finaleVote => (party?.finale.voteSeconds ?? 15) * 1000,
      MatchPhase.finaleWager => (party?.finale.wagerSeconds ?? 20) * 1000,
      MatchPhase.podium => 15000,
      _ => 1000,
    };
    final ticking = switch (m.phaseKind) {
      MatchPhase.question || MatchPhase.finaleVote || MatchPhase.finaleWager => true,
      MatchPhase.reveal || MatchPhase.leaderboard => party != null,
      _ => false,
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
          IconButton(
            onPressed: onLeave,
            icon: Icon(
              onLeave == null ? LammaIcons.live : LammaIcons.close,
              color: c.textSecondary,
            ),
          ),
          TimerRing(
            deadline: ticking ? deadline : null,
            totalMs: totalMs,
            onExpired: () {},
            size: 50,
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: m.isFinaleItem
                ? Text(
                    l10n.finaleQuestionBadge,
                    style: LammaType.titleMd.copyWith(color: c.saffronText),
                  )
                : ProgressPill(done: idx < 0 ? 0 : (idx + 1).clamp(0, total), total: total),
          ),
          const SizedBox(width: LammaSpace.md),
          if (m.isReferee)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: LammaSpace.sm),
              child: Chip(
                avatar: Icon(LammaIcons.gavel, size: LammaIconSize.sm, color: c.saffronText),
                label: Text(l10n.refereeBadge),
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (m.phaseKind == MatchPhase.question && !m.isReferee) ...[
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
    required this.answered,
  });

  final List<Standing> standings;
  final String myId;
  final Set<String> eliminated;
  final int answered;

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
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: c.surfaceRaised,
                    child: Text(
                      s.name.isEmpty ? '?' : s.name.characters.first,
                      style: LammaType.labelMd.copyWith(color: c.textPrimary),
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
                      child: LammaEmoji('🔥', size: LammaIconSize.xs),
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

/// Speech bubble anchored to Nour for the AI host lines.
class HostBubble extends StatelessWidget {
  const HostBubble({required this.text, required this.mood, super.key});

  final String text;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return PopIn(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Mascot(size: 44, mood: mood),
          const SizedBox(width: 6),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: LammaSpace.md,
                vertical: LammaSpace.sm,
              ),
              decoration: ShapeDecoration(
                color: c.surfaceRaised,
                shape: LammaShape.squircle(LammaRadius.md, side: BorderSide(color: c.outline)),
              ),
              child: Text(text, style: LammaType.bodyMd.copyWith(color: c.textPrimary)),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhaseBody extends ConsumerWidget {
  const _PhaseBody({
    required this.m,
    required this.myId,
    required this.showdown,
    required this.deadline,
    required this.onAnswer,
    required this.onBuzz,
    required this.onWager,
    required this.onLeave,
    required this.onPick,
    required this.onNext,
    required this.onOverride,
    required this.onVote,
    required this.onFinaleWager,
    super.key,
  });

  final Future<bool> Function(int) onPick;
  final VoidCallback onNext;
  final void Function(String userId, bool isCorrect) onOverride;
  final Future<bool> Function(String) onVote;
  final Future<bool> Function(int) onFinaleWager;
  final LiveMatchState m;
  final String myId;
  final bool showdown;
  final DateTime? deadline;
  final Future<void> Function(AnswerPayload) onAnswer;
  final VoidCallback onBuzz;
  final Future<bool> Function(int) onWager;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final l10n = context.l10n;
    if (m.isParty) {
      final party = _partyBody(context);
      if (party != null) return party;
    }
    switch (m.phaseKind) {
      case MatchPhase.starting:
        if (showdown && m.standings.length == 2) {
          return _VersusIntro(standings: m.standings, myId: myId, deadline: deadline);
        }
        return Column(
          children: [
            Expanded(
              child: _Countdown(deadline: deadline, title: m.started?.quizTitle ?? ''),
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
                  child: PromptView(
                    prompt: m.item!.item.prompt,
                    mediaUrl: _url(m, m.item!.item.prompt.mediaId),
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
        return ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            PopIn(
              child: PromptView(
                prompt: item.item.prompt,
                mediaUrl: _url(m, item.item.prompt.mediaId),
              ),
            ),
            const SizedBox(height: LammaSpace.lg),
            if (m.isParty && m.isFinaleItem) ...[
              FinaleBadge(difficulty: item.difficulty ?? m.finale?.difficulty, bet: m.finaleBet),
              const SizedBox(height: LammaSpace.lg),
            ] else if (m.isParty && !m.spectating) ...[
              ConfidencePicker(
                count: m.itemCount,
                used: m.picksUsed,
                picked: m.pick,
                enabled: canAct,
                onPick: onPick,
              ),
              const SizedBox(height: LammaSpace.lg),
            ],
            if (buzzer && m.buzzWinnerId == null && !m.spectating)
              _ArtButton(emoji: '🔔', onPressed: onBuzz)
            else
              Opacity(
                opacity: canAct && (!_needsPick) ? 1 : 0.6,
                child: IgnorePointer(
                  ignoring: !canAct || _needsPick,
                  child: _LiveInput(
                    key: ValueKey('input-${item.itemIdx}'),
                    m: m,
                    item: item,
                    onAnswer: onAnswer,
                  ),
                ),
              ),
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
            if (item != null)
              PromptView(
                prompt: item.item.prompt,
                compact: true,
                mediaUrl: _url(m, item.item.prompt.mediaId),
              ),
            const SizedBox(height: LammaSpace.md),
            PopIn(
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
        return ListView(
          padding: const EdgeInsets.all(LammaSpace.gutter),
          children: [
            if (sorted.isNotEmpty)
              _Podium(top: sorted.take(3).toList(), myId: myId, xp: m.podium?.xp[myId]),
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
                      PopIn(child: _AwardRow(award: a)),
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
            const SizedBox(height: LammaSpace.lg),
            LammaButton(label: l10n.ok, onPressed: onLeave),
          ],
        );
      case MatchPhase.paused:
        return const Center(child: LammaEmoji('⏸', size: 52));
      case MatchPhase.aborted:
        return Center(
          child: LammaButton(label: l10n.ok, expand: false, onPressed: onLeave),
        );
      case MatchPhase.unknown:
        return const Center(child: Mascot(size: 100, mood: MascotMood.thinking));
    }
  }

  bool get _needsPick => m.isParty && !m.isFinaleItem && m.pick == null && m.myAnswer == null;

  String _revealText() {
    final r = m.reveal;
    return r?.correct?.text ??
        _optionText(m.item, r?.correct?.optionId) ??
        r?.correct?.value?.toString() ??
        r?.correct?.regionId ??
        r?.correct?.emoji ??
        r?.correct?.pointText ??
        '';
  }

  /// Party phases with their own layout; null falls through to the shared one.
  Widget? _partyBody(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final item = m.item;
    switch (m.phaseKind) {
      case MatchPhase.question:
      case MatchPhase.locked:
        if (!m.isReferee || item == null) return null;
        return PartyHostQuestion(
          prompt: PopIn(
            child: PromptView(
              prompt: item.item.prompt,
              mediaUrl: _url(m, item.item.prompt.mediaId),
            ),
          ),
          finaleBadge: m.isFinaleItem
              ? FinaleBadge(difficulty: item.difficulty ?? m.finale?.difficulty)
              : null,
          answered: m.answered,
          total: m.total,
          locked: m.phaseKind == MatchPhase.locked,
          onClose: onNext,
        );
      case MatchPhase.reveal:
        final r = m.reveal;
        final order = List<Standing>.of(m.standings)..sort((a, b) => b.score.compareTo(a.score));
        final mine = r?.forUser(myId);
        return PartyReviewBody(
          isHost: m.isHost,
          onNext: onNext,
          prompt: item == null
              ? null
              : PromptView(
                  prompt: item.item.prompt,
                  compact: true,
                  mediaUrl: _url(m, item.item.prompt.mediaId),
                ),
          explanation: r?.explanation,
          correctCard: PopIn(
            child: GlowCard(
              glow: GlowLevel.card,
              accent: c.correct,
              child: Row(
                children: [
                  Icon(LammaIcons.checkCircle, color: c.correct, size: LammaIconSize.xl),
                  const SizedBox(width: LammaSpace.sm + 2),
                  Expanded(
                    child: Text(
                      _revealText(),
                      style: LammaType.displaySm.copyWith(color: c.correct),
                    ),
                  ),
                  if (mine != null)
                    Text(
                      mine.points > 0 ? '+${mine.points}' : '${mine.points}',
                      style: LammaType.displaySm.copyWith(
                        color: mine.isCorrect ? c.saffronText : c.wrong,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                ],
              ),
            ),
          ),
          rows: [
            for (final s in order)
              if (r?.forUser(s.userId) case final p?)
                _maybePop(
                  highlight: m.lastCorrectedUserId == s.userId,
                  child: ReviewRow(
                    key: ValueKey('review-${s.userId}'),
                    name: s.name,
                    answer: describeAnswer(item, p.payload, l10n),
                    isCorrect: p.isCorrect,
                    points: p.points,
                    highlight: s.userId == myId,
                    onFlip: m.isHost && s.userId != myId && p.payload != null
                        ? () => onOverride(s.userId, !p.isCorrect)
                        : null,
                  ),
                ),
          ],
        );
      case MatchPhase.leaderboard:
        return Column(
          children: [
            Expanded(
              child: _StandingsList(standings: m.standings, myId: myId),
            ),
            if (m.isHost)
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  LammaSpace.gutter,
                  0,
                  LammaSpace.gutter,
                  LammaSpace.sm,
                ),
                child: LammaButton(
                  label: l10n.continuePlaying,
                  icon: const Icon(LammaIcons.arrowForward),
                  onPressed: onNext,
                ),
              ),
          ],
        );
      case MatchPhase.finaleVote:
        return FinaleVoteBody(
          finale: m.finale,
          myVote: m.myVote,
          isHost: m.isReferee,
          onVote: onVote,
          onNext: onNext,
        );
      case MatchPhase.finaleWager:
        return FinaleWagerBody(
          difficulty: m.finale?.difficulty,
          max: m.finaleMax,
          score: m.myScore,
          bet: m.finaleBet,
          isHost: m.isReferee,
          onWager: onFinaleWager,
          onNext: onNext,
        );
      default:
        return null;
    }
  }

  Widget _maybePop({required bool highlight, required Widget child}) =>
      highlight ? PopIn(key: ValueKey('pop-${m.correctionSeq}'), child: child) : child;

  Future<void> _wager(BuildContext context, WidgetRef ref) async {
    final w = m.rules?['wager'] as Map<String, dynamic>? ?? const {};
    final min = (w['min'] as num?)?.toInt() ?? 0;
    final max = (w['max'] as num?)?.toInt() ?? 1000;
    final score = m.standingOf(myId)?.score ?? 0;
    final hi = max < (score > min ? score : min) ? max : (score > min ? score : min);
    final bet = await showWagerSheet(context, min: min, max: hi, score: score);
    if (bet != null) await onWager(bet);
  }

  static String? _url(LiveMatchState m, String? mediaId) {
    if (mediaId == null) return null;
    for (final p in m.item?.preload ?? const <PreloadEntry>[]) {
      if (p.id == mediaId || p.assetId == mediaId) return resolveMediaUrl(p.imageUrl());
    }
    return null;
  }

  static String? _optionText(MatchItem? item, String? optionId) {
    if (item == null || optionId == null) return null;
    for (final o in item.item.input.options ?? const <Option>[]) {
      if (o.id == optionId) return o.text;
    }
    return null;
  }
}

class _LiveInput extends StatefulWidget {
  const _LiveInput({required this.m, required this.item, required this.onAnswer, super.key});

  final LiveMatchState m;
  final MatchItem item;
  final Future<void> Function(AnswerPayload) onAnswer;

  @override
  State<_LiveInput> createState() => _LiveInputState();
}

class _LiveInputState extends State<_LiveInput> {
  final _text = TextEditingController();
  String? _picked;
  final Map<String, String> _buckets = {};
  List<String>? _order;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final input = widget.item.item.input;
    final answered = widget.m.myAnswer != null;
    final state = answered ? PickState.pending : PickState.none;
    switch (input.kind) {
      case InputKind.mcq:
        return McqOptions(
          options: input.options ?? const [],
          picked: _picked,
          pickState: state,
          onPick: (o) {
            setState(() => _picked = o.id);
            widget.onAnswer(OptionAnswer(o.id));
          },
        );
      case InputKind.trueFalse:
        return TrueFalseInput(
          picked: _picked == null ? null : _picked == 'true',
          pickState: state,
          onPick: (v) {
            setState(() => _picked = '$v');
            widget.onAnswer(TrueFalseAnswer(v));
          },
        );
      case InputKind.emoji:
        return EmojiInput(
          options: input.emojiOptions ?? const [],
          picked: _picked,
          pickState: state,
          onPick: (e) {
            setState(() => _picked = e);
            widget.onAnswer(EmojiAnswer(e));
          },
        );
      case InputKind.slider:
        return SliderInput(
          range: input.range ?? const SliderRange(min: 0, max: 100),
          answered: answered,
          onSubmit: (v) => widget.onAnswer(SliderAnswer(v)),
        );
      case InputKind.tapRegion:
        final chips =
            widget.item.pool ??
            widget.item.regions
                ?.map((r) => Option(id: r.id, text: r.label ?? r.svgId ?? r.id))
                .toList() ??
            const <Option>[];
        Widget chipWrap(BuildContext _) => Wrap(
          spacing: LammaSpace.sm,
          runSpacing: LammaSpace.sm,
          children: [
            for (final o in chips)
              ChoiceChip(
                label: Text(o.text ?? o.id),
                selected: _picked == o.id,
                onSelected: answered
                    ? null
                    : (_) {
                        setState(() => _picked = o.id);
                        widget.onAnswer(RegionAnswer(o.id));
                      },
              ),
          ],
        );
        final mapId = widget.item.mapAssetId;
        if (mapId == null || widget.item.pool != null) return chipWrap(context);
        // The question body scrolls, so the globe takes a fixed share of the screen.
        return SizedBox(
          height: (MediaQuery.sizeOf(context).height * 0.55).clamp(260.0, 420.0),
          child: GlobeQuizBoard(
            mapAssetId: mapId,
            regions: widget.item.regions ?? const <Region>[],
            answered: {?_picked: null},
            enabled: !answered,
            onRegionTap: (id) {
              setState(() => _picked = id);
              widget.onAnswer(RegionAnswer(id));
            },
            fallback: chipWrap,
          ),
        );
      case InputKind.dragOrder:
        final items = widget.item.pool ?? const <Option>[];
        _order ??= items.map((o) => o.id).toList();
        return Column(
          children: [
            for (final id in _order!)
              ListTile(
                dense: true,
                title: Text(
                  items
                          .firstWhere(
                            (o) => o.id == id,
                            orElse: () => Option(id: id, text: id),
                          )
                          .text ??
                      id,
                ),
              ),
            LammaButton(
              label: l10n.confirmAnswer,
              icon: const Icon(LammaIcons.check),
              size: LammaButtonSize.md,
              onPressed: answered ? null : () => widget.onAnswer(OrderAnswer(_order!)),
            ),
          ],
        );
      case InputKind.dragBucket:
        return LammaButton(
          label: l10n.confirmAnswer,
          icon: const Icon(LammaIcons.check),
          size: LammaButtonSize.md,
          onPressed: answered ? null : () => widget.onAnswer(BucketsAnswer(_buckets)),
        );
      case InputKind.typed:
      case InputKind.handwriting:
      case InputKind.voice:
        return TextField(
          controller: _text,
          autofocus: true,
          enabled: !answered,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.send,
          style: LammaType.titleLg.copyWith(color: c.textPrimary),
          decoration: InputDecoration(
            hintText: '…',
            suffixIcon: IconButton(
              icon: const Icon(LammaIcons.send),
              onPressed: answered ? null : _sendText,
            ),
          ),
          onSubmitted: (_) => _sendText(),
        );
      default:
        return InputComingSoon(label: input.kind.wire);
    }
  }

  void _sendText() {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    widget.onAnswer(TextAnswer(t));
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
                        '${i + 1}',
                        style: LammaType.titleLg.copyWith(color: c.textSecondary),
                      ),
                    ),
                    Expanded(
                      child: Text(s.name, style: LammaType.titleMd.copyWith(color: c.textPrimary)),
                    ),
                    if (s.streak >= 3)
                      const Padding(
                        padding: EdgeInsetsDirectional.only(end: LammaSpace.xs),
                        child: LammaEmoji('🔥', size: LammaIconSize.md),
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
  const _Countdown({required this.deadline, required this.title});

  final DateTime? deadline;
  final String title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Mascot(size: 110, mood: MascotMood.celebrate),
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
            UserAvatar(name: s.name, imageUrl: s.avatarUrl, size: 64),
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
  const _Podium({required this.top, required this.myId, this.xp});

  /// Best first; one to three players.
  final List<Standing> top;
  final String myId;
  final int? xp;

  static const PaneHue _hue = PaneHue.night;
  static const List<double> _steps = [84, 60, 44];
  static const List<int> _delays = [500, 250, 0];

  @override
  Widget build(BuildContext context) {
    final pane = LammaPanes.of(_hue);
    Widget place(int rank) {
      final s = top[rank];
      final first = rank == 0;
      return Expanded(
        child: PopIn(
          delay: Duration(milliseconds: _delays[rank]),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LammaEmoji(const ['🥇', '🥈', '🥉'][rank], size: first ? 48 : 36),
              const SizedBox(height: LammaSpace.xs),
              UserAvatar(name: s.name, imageUrl: s.avatarUrl, size: first ? 60 : 48),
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

class _AwardRow extends StatelessWidget {
  const _AwardRow({required this.award});

  final MatchAward award;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: LammaSpace.md),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              color: c.surfaceGlass,
              shape: LammaShape.squircle(LammaRadius.sm),
            ),
            child: LammaEmoji(award.emoji, size: LammaIconSize.xl),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  award.key.replaceAll('_', ' '),
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  award.name,
                  style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (award.value != null) ...[
            const SizedBox(width: LammaSpace.sm),
            Text(
              '${award.value}',
              style: LammaType.statMd.copyWith(color: c.textSecondary),
              textDirection: TextDirection.ltr,
            ),
          ],
        ],
      ),
    );
  }
}
