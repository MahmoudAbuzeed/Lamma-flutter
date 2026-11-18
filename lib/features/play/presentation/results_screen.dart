import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../data/play_outbox.dart';
import '../domain/play_models.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import 'play_screen.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({
    required this.quizId,
    required this.modeRef,
    super.key,
    this.playContext = 'SOLO',
    this.packId,
    this.difficulty,
  });

  final String quizId;
  final String modeRef;
  final String playContext;
  final String? packId;
  final String? difficulty;

  @override
  ConsumerState<ResultsScreen> createState() => _ResultsScreenState();
}

class _ResultsScreenState extends ConsumerState<ResultsScreen> {
  late final PlayArgs args = PlayArgs(
    quizId: widget.quizId,
    modeRef: widget.modeRef,
    context: parsePlayContext(widget.playContext),
    packId: widget.packId,
    difficulty: PlayDifficulty.tryParse(widget.difficulty) ?? PlayDifficulty.medium,
  );
  bool _celebrated = false;

  /// Nour lands in the result's mood a frame after it arrives, so the change pops.
  MascotMood _mood = MascotMood.thinking;

  static MascotMood _moodFor(double pct) =>
      pct >= 0.9 ? MascotMood.celebrate : (pct >= 0.5 ? MascotMood.happy : MascotMood.thinking);

  void _celebrate(PlayResult r) {
    if (_celebrated) return;
    _celebrated = true;
    ref.read(sfxServiceProvider).play(r.isPerfect ? Sfx.podium : Sfx.reveal);
    ref.read(hapticsProvider).heavy();
    final mood = _moodFor(r.pct);
    if (context.motion.structure) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _mood = mood);
      });
    } else {
      _mood = mood;
    }
    if (r.isPerfect || r.pct >= 0.9) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ConfettiBurst.show(context, tier: ref.read(deviceTierProvider));
      });
    }
    Future<void>.delayed(const Duration(milliseconds: 1500), _showBadges);
  }

  Future<void> _showBadges() async {
    if (!mounted) return;
    final badges = ref.read(badgeUnlockQueueProvider.notifier).drain();
    for (final b in badges) {
      if (!mounted) return;
      await showBadgeUnlock(context, b);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final s = ref.watch(playSessionProvider(args));
    final result = s.result;
    final isGuest = ref.watch(authControllerProvider.select((a) => a.isGuest));
    if (result != null) _celebrate(result);
    final prevBest = s.mode == null ? null : s.detail?.bestFor(s.mode!.id)?.bestScore;
    final newBest = result != null && result.score > 0 && result.score > (prevBest ?? 0);
    final mood = result == null ? MascotMood.thinking : _mood;
    return LammaScaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  Center(child: Mascot(size: 120, mood: mood)),
                  const SizedBox(height: 8),
                  Center(
                    child: CountUp(
                      value: result?.score ?? s.localScore,
                      style: LammaType.numberScore.copyWith(color: c.saffronText),
                    ),
                  ),
                  Center(
                    child: Text(
                      result == null
                          ? (s.status == PlayStatus.submitting ? l10n.loading : '')
                          : (result.isPerfect
                                ? l10n.perfect
                                : '${result.correct} / ${result.total}'),
                      style: LammaType.displaySm.copyWith(
                        color: result?.isPerfect ?? false ? c.correct : c.textSecondary,
                      ),
                      textDirection: TextDirection.ltr,
                    ),
                  ),
                  if (s.difficulty != null) ...[
                    const SizedBox(height: 6),
                    Center(child: DifficultyBadge(level: s.difficulty)),
                  ],
                  if (result != null) ...[
                    const SizedBox(height: 4),
                    Center(
                      child: StarRating(
                        stars: starsFor(result.correct, result.total),
                        onStar: (_) =>
                            ref.read(sfxServiceProvider).play(Sfx.correctShort, volume: 0.7),
                      ),
                    ),
                  ],
                  if (newBest)
                    Center(
                      child: PopIn(
                        delay: Motion.celebrate,
                        child: Container(
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: ShapeDecoration(
                            color: c.coin.withValues(alpha: 0.18),
                            shape: StadiumBorder(side: BorderSide(color: c.coin)),
                          ),
                          child: Text(
                            '🏆 ${l10n.newBest}',
                            style: LammaType.labelLg.copyWith(color: c.coinText),
                          ),
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (result != null)
                    StaggerIn(
                      index: 1,
                      child: Row(
                        children: [
                          _Stat(
                            emoji: '🔥',
                            label: l10n.streak,
                            value: CountUp(
                              value: result.bestStreak,
                              style: LammaType.displaySm.copyWith(color: c.flameText),
                              duration: Motion.slow,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _Stat(
                            emoji: '✨',
                            label: l10n.xp,
                            value: CountUp(
                              value: result.xpAwarded,
                              format: (n) => '+$n',
                              style: LammaType.displaySm.copyWith(color: c.xp),
                              duration: Motion.slow,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _Stat(
                            emoji: '🏆',
                            label: l10n.leaderboard,
                            value: result.rank == null
                                ? Text(
                                    '—',
                                    style: LammaType.displaySm.copyWith(color: c.saffronText),
                                  )
                                : CountUp(
                                    value: result.rank!,
                                    format: (n) => '#$n',
                                    style: LammaType.displaySm.copyWith(color: c.saffronText),
                                    duration: Motion.slow,
                                  ),
                          ),
                        ],
                      ),
                    ),
                  if (result?.progress?.completedMissions.isNotEmpty ?? false) ...[
                    const SizedBox(height: 12),
                    for (final m in result!.progress!.completedMissions)
                      StaggerIn(
                        index: 2,
                        child: GlowCard(
                          glow: GlowLevel.soft,
                          accent: c.correct,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              const Text('🎯', style: TextStyle(fontSize: 20)),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${m['slug']}',
                                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                                ),
                              ),
                              Text(
                                '✨ ${m['rewardXp']}  🪙 ${m['rewardCoins']}',
                                style: LammaType.labelLg.copyWith(color: c.coinText),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                  if (isGuest) ...[
                    const SizedBox(height: LammaSpace.md),
                    SignInBanner(body: l10n.guestNudge),
                  ],
                  if (s.queued) ...[
                    const SizedBox(height: 12),
                    GlowCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Text(
                            '📮 ${l10n.playQueued}',
                            textAlign: TextAlign.center,
                            style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          LammaButton(
                            label: l10n.sendNow,
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () async {
                              final sent = await ref.read(playOutboxProvider.notifier).flush();
                              if (sent > 0 && context.mounted) showToast(context, l10n.playSent);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (s.error != null) ...[
                    const SizedBox(height: 12),
                    GlowCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        children: [
                          Text(
                            describeError(context, s.error!),
                            style: LammaType.bodyMd.copyWith(color: c.wrong),
                          ),
                          const SizedBox(height: 8),
                          LammaButton(
                            label: l10n.retry,
                            kind: LammaButtonKind.secondary,
                            size: LammaButtonSize.md,
                            onPressed: () => ref.read(playSessionProvider(args).notifier).submit(),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  for (final (i, item) in s.items.indexed)
                    StaggerIn(
                      index: 3 + i,
                      child: _ReviewRow(
                        index: i,
                        prompt: item.prompt.text ?? item.prompt.kind.wire,
                        answer: s.answers[item.id],
                        server: result?.forItem(item.id),
                        onDispute:
                            item.input.kind.isText &&
                                result != null &&
                                (result.forItem(item.id)?.isCorrect == false)
                            ? () => _dispute(item.id, s)
                            : null,
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(LammaSpace.gutter, 8, LammaSpace.gutter, 12),
              child: Row(
                children: [
                  Expanded(
                    child: LammaButton(
                      label: l10n.playAgain,
                      icon: const Icon(Icons.replay_rounded),
                      kind: LammaButtonKind.secondary,
                      size: LammaButtonSize.md,
                      onPressed: () {
                        ref.invalidate(playSessionProvider(args));
                        context.pushReplacement(
                          // The choice, not the drawn level: a random play draws again.
                          Routes.play(
                            widget.quizId,
                            widget.modeRef,
                            context: widget.playContext,
                            packId: widget.packId,
                            difficulty: widget.difficulty,
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: LammaSpace.sm),
                  Expanded(
                    // Back to the quiz the play started from (pack, playlist,
                    // Daily…); Home only when the results were opened cold.
                    child: LammaButton(
                      label: l10n.done,
                      size: LammaButtonSize.md,
                      onPressed: () => LammaAppBar.back(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _dispute(String itemId, PlaySessionState s) async {
    final typed = (s.answers[itemId]?.payload.toJson()['text'] as String?) ?? '';
    try {
      final res = await ref
          .read(quizRepositoryProvider)
          .dispute(
            widget.quizId,
            itemId: itemId,
            typed: typed,
            version: s.detail?.card.publishedVersion,
          );
      if (mounted) {
        showToast(
          context,
          res['verdict']?.toString() ?? res['message']?.toString() ?? context.l10n.ok,
        );
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.emoji, required this.label, required this.value});

  final String emoji;
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Expanded(
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Column(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            Directionality(textDirection: TextDirection.ltr, child: value),
            Text(label, style: LammaType.labelSm.copyWith(color: c.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.index,
    required this.prompt,
    required this.answer,
    required this.server,
    this.onDispute,
  });

  final int index;
  final String prompt;
  final ItemAnswer? answer;
  final PerItemResult? server;
  final VoidCallback? onDispute;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final correct = server?.isCorrect ?? answer?.correct;
    final reveal = server?.reveal ?? answer?.reveal;
    final yours = answer?.payload.toJson().values.map((v) => v.toString()).join(', ');
    final revealText =
        reveal?.text ??
        reveal?.optionId ??
        reveal?.value?.toString() ??
        reveal?.regionId ??
        reveal?.emoji ??
        reveal?.pointText ??
        '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        // The dispute button's 48 pt target sets the height of wrong rows; every row matches it.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Row(
            children: [
              PopIn(
                delay: Motion.stagger(index),
                child: Text(
                  correct == true ? '✅' : (correct == false ? '❌' : '⏭️'),
                  style: const TextStyle(fontSize: 18),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      prompt,
                      style: LammaType.titleMd.copyWith(color: c.textPrimary),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (correct != true && revealText.isNotEmpty)
                      Text('🎯 $revealText', style: LammaType.labelLg.copyWith(color: c.correct)),
                    if (correct == false && yours != null && yours.isNotEmpty)
                      Text('✍️ $yours', style: LammaType.labelMd.copyWith(color: c.wrong)),
                    if (server?.explanation != null && server!.explanation!.isNotEmpty)
                      Text(
                        server!.explanation!,
                        style: LammaType.bodySm.copyWith(color: c.textSecondary),
                      ),
                  ],
                ),
              ),
              if (server != null)
                Text(
                  // A HARD wrong penalty is negative; never "+-250".
                  server!.points < 0 ? '${server!.points}' : '+${server!.points}',
                  style: LammaType.labelLg.copyWith(
                    color: server!.points > 0 ? c.saffronText : c.textMuted,
                  ),
                  textDirection: TextDirection.ltr,
                ),
              if (onDispute != null)
                IconButton(
                  onPressed: onDispute,
                  tooltip: context.l10n.disputeAnswer,
                  icon: Icon(Icons.gavel_rounded, size: 18, color: c.textMuted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen badge card: a "?" card turns over to the badge, then confetti.
Future<void> showBadgeUnlock(BuildContext context, Map<String, dynamic> badge) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.7),
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      child: _BadgeReveal(badge: badge),
    ),
  );
}

class _BadgeReveal extends StatefulWidget {
  const _BadgeReveal({required this.badge});

  final Map<String, dynamic> badge;

  @override
  State<_BadgeReveal> createState() => _BadgeRevealState();
}

class _BadgeRevealState extends State<_BadgeReveal> {
  bool _flipped = false;
  Timer? _turn;
  Timer? _confetti;

  @override
  void initState() {
    super.initState();
    _turn = Timer(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _flipped = true);
    });
    _confetti = Timer(const Duration(milliseconds: 140) + Motion.slow, () {
      if (mounted) ConfettiBurst.show(context, count: 80);
    });
  }

  @override
  void dispose() {
    _turn?.cancel();
    _confetti?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final badge = widget.badge;
    return FlipCard(
      flipped: _flipped,
      duration: Motion.slow,
      front: GlowCard(
        glow: GlowLevel.hero,
        radius: LammaRadius.xl,
        padding: const EdgeInsets.all(24),
        child: SizedBox(
          height: 220,
          child: Center(
            child: Text(
              '?',
              style: LammaType.displayXl.copyWith(color: c.saffronText),
              textDirection: TextDirection.ltr,
            ),
          ),
        ),
      ),
      back: GlowCard(
        glow: GlowLevel.hero,
        radius: LammaRadius.xl,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(badge['icon']?.toString() ?? '🏅', style: const TextStyle(fontSize: 64)),
            const SizedBox(height: 8),
            Text(
              badge['name']?.toString() ?? '',
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              badge['description']?.toString() ?? '',
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= ((badge['maxLevel'] as num?)?.toInt() ?? 1); i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(
                      Icons.circle,
                      size: 10,
                      color: i <= ((badge['level'] as num?)?.toInt() ?? 1)
                          ? c.saffron
                          : c.outlineStrong,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('✨ +${badge['xpReward'] ?? 0}', style: LammaType.titleLg.copyWith(color: c.xp)),
            const SizedBox(height: 16),
            LammaButton(
              label: context.l10n.ok,
              size: LammaButtonSize.md,
              onPressed: () => Navigator.pop(context),
            ),
          ],
        ),
      ),
    );
  }
}
