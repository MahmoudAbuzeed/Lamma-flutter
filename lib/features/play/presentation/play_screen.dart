import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/flags/feature_flags.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/media/picture_cache.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../monetization/presentation/premium_gate.dart';
import '../../progress/data/progress_repository.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/bank.dart';
import '../../quiz/domain/quiz_detail.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../domain/play_models.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../hud/mascot_peek.dart';
import '../hud/play_hud.dart';
import '../hud/play_keys.dart';
import '../hud/streak_banner.dart';
import '../inputs/handwriting_input.dart';
import '../inputs/typed_answer_field.dart';
import '../inputs/voice_input.dart';
import '../renderers/renderers.dart';
import 'mode_intro_card.dart';

PlayContext parsePlayContext(String s) => switch (s.toUpperCase()) {
  'DAILY' => PlayContext.daily,
  'PACK' => PlayContext.pack,
  _ => PlayContext.solo,
};

class PlayScreen extends ConsumerStatefulWidget {
  const PlayScreen({
    required this.quizId,
    required this.modeRef,
    super.key,
    this.playContext = 'SOLO',
    this.packId,
    this.difficulty,
    this.answers,
    this.dare,
  });

  final String quizId;
  final String modeRef;
  final String playContext;
  final String? packId;

  /// `EASY | MEDIUM | HARD | RANDOM` (the player's choice; random is drawn by the engine).
  final String? difficulty;

  /// `choices | typing`, picked before the start for the whole play.
  final String? answers;

  /// The code of the dare this round belongs to.
  final String? dare;

  @override
  ConsumerState<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends ConsumerState<PlayScreen> {
  late final PlayArgs args = PlayArgs(
    quizId: widget.quizId,
    modeRef: widget.modeRef,
    context: parsePlayContext(widget.playContext),
    packId: widget.packId,
    difficulty: PlayDifficulty.tryParse(widget.difficulty) ?? PlayDifficulty.medium,
    answerWay: AnswerWay.fromWire(widget.answers),
    dare: widget.dare,
  );
  final _scorePill = GlobalKey(debugLabel: 'scorePill');
  bool _started = false;
  bool _navigated = false;

  /// Countdown shown on the intro: null while preloading, 3, 2, 1, then 0 for the go line.
  int? _count;

  /// Hidden and shown, never inactive alone: a call banner or Control Center is
  /// not leaving the app.
  late final AppLifecycleListener _lifecycle;

  /// What the last trip out of the app cost, said once the player is back.
  LeftAppCost _awayCost = LeftAppCost.none;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onShow: _onShow);
    // The session outlives this screen so the results can read it; a new play
    // screen for the same quiz is a new game, not those results again.
    final session = playSessionProvider(args);
    if (ref.exists(session) &&
        ref.read(session).status != PlayStatus.loading &&
        ref.read(session).status != PlayStatus.ready) {
      ref.invalidate(session);
    }
    ref
      ..listenManual(
        playSessionProvider(args).select((s) => s.status),
        (prev, status) => _onStatus(status),
      )
      ..listenManual(playSessionProvider(args).select((s) => s.streak), _onStreak)
      ..listenManual(
        playSessionProvider(args).select((s) => s.stopReason),
        (_, reason) => _onStop(reason),
      );
    // The session may already be ready (a replay rebuilt it before this screen mounted).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onStatus(ref.read(playSessionProvider(args)).status);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _onHide() {
    final cost = ref.read(playSessionProvider(args).notifier).appHidden();
    if (cost != LeftAppCost.none) _awayCost = cost;
  }

  void _onShow() {
    ref.read(playSessionProvider(args).notifier).appShown();
    final cost = _awayCost;
    _awayCost = LeftAppCost.none;
    if (!mounted || cost == LeftAppCost.none) return;
    final l10n = context.l10n;
    showToast(
      context,
      cost == LeftAppCost.questionLost ? l10n.leftAppQuestionLost : l10n.leftAppUnranked,
    );
  }

  void _onStatus(PlayStatus status) {
    if (status == PlayStatus.ready && !_started) {
      _started = true;
      unawaited(_preloadThenCountdown());
    }
    if ((status == PlayStatus.finished ||
            status == PlayStatus.submitting ||
            status == PlayStatus.submitted) &&
        !_navigated) {
      _navigated = true;
      if (_giveUpDialog case final dialog? when dialog.mounted) Navigator.pop(dialog, false);
      context.pushReplacement(
        Routes.results(
          widget.quizId,
          widget.modeRef,
          context: widget.playContext,
          packId: widget.packId,
          difficulty: widget.difficulty,
          answers: widget.answers,
          dare: widget.dare,
        ),
      );
    }
  }

  void _onStreak(int? prev, int next) {
    final milestone = streakMilestone(prev ?? 0, next);
    if (milestone == null || !mounted || !ref.read(playSessionProvider(args)).isRunning) return;
    unawaited(ref.read(sfxServiceProvider).play(Sfx.streak));
    unawaited(ref.read(hapticsProvider).streak());
    StreakBanner.show(context, streak: milestone);
    if (milestone >= 5) {
      ConfettiBurst.show(
        context,
        count: 30,
        duration: Motion.celebrate,
        tier: ref.read(deviceTierProvider),
      );
    }
  }

  void _onStop(StopReason reason) {
    if (reason == StopReason.eliminated || reason == StopReason.suddenDeath) {
      unawaited(ref.read(sfxServiceProvider).play(Sfx.eliminated));
      ref.read(hapticsProvider).heavy();
    }
  }

  bool get _stillReady => ref.read(playSessionProvider(args)).status == PlayStatus.ready;

  /// Preloads the quiz's images (capped), runs the 3-2-1, then starts the clock on "go".
  Future<void> _preloadThenCountdown() async {
    final decor = context.motion.decor;
    final s = ref.read(playSessionProvider(args));
    final urls =
        s.detail?.preload
            .where((p) => p.kind == 'image')
            .map((p) => p.mediaLink)
            .whereType<String>()
            .toList() ??
        const <String>[];
    // The cat that marks a streak, and Nour's moods: both would otherwise be decoded in the
    // frame of a right answer. They load during the countdown; nothing waits for them.
    if (decor) {
      unawaited(
        precacheImage(
          AssetImage('assets/emoji/animated/${LammaEmoji.keyOf('🐈')}.png'),
          context,
        ).catchError((_) {}),
      );
    }
    unawaited(Mascot.precacheAll());
    final futures = urls
        .take(12)
        .map((u) => precacheImage(pictureProvider(u), context, onError: (_, _) {}))
        .toList();
    // The rest of a long quiz comes while the first questions are played.
    if (urls.length > 12) {
      final cache = ref.read(pictureCacheProvider);
      unawaited(Future.wait(futures).then((_) => cache.warm(urls.skip(12))));
    }
    await Future.wait(futures).timeout(const Duration(seconds: 3), onTimeout: () => const []);
    if (!mounted || !_stillReady) return;
    final sfx = ref.read(sfxServiceProvider);
    if (decor) {
      for (final n in const [3, 2, 1]) {
        setState(() => _count = n);
        unawaited(sfx.play(Sfx.countdown, volume: 0.7));
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (!mounted || !_stillReady) return;
      }
      setState(() => _count = 0);
      unawaited(sfx.play(Sfx.go, volume: 0.7));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    } else {
      setState(() => _count = 0);
      unawaited(sfx.play(Sfx.go, volume: 0.7));
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (!mounted || !_stillReady) return;
    ref.read(playSessionProvider(args).notifier).start();
    ref
        .read(analyticsProvider)
        .track(
          'play_start',
          props: {
            'quiz': widget.quizId,
            'mode': widget.modeRef,
            'difficulty': ref.read(playSessionProvider(args)).difficulty?.wire,
            'context': widget.playContext,
          },
        );
    unawaited(_maybeAskWager());
  }

  Future<void> _maybeAskWager() async {
    final s = ref.read(playSessionProvider(args));
    if (!s.isWagerMode || !mounted) return;
    final (lo, hi) = s.wagerRange;
    final bet = await showWagerSheet(context, min: lo, max: hi, score: s.localScore);
    if (bet != null) ref.read(playSessionProvider(args).notifier).placeWager(bet);
  }

  /// The give-up dialog while it is open. The clock does not stop for it (a
  /// pause button would be a free think), so a play that ends under it closes it.
  BuildContext? _giveUpDialog;

  Future<void> _confirmGiveUp() async {
    final l10n = context.l10n;
    final session = ref.read(playSessionProvider(args));
    final timed = session.deadline != null && session.clockFrozenAt == null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        _giveUpDialog = ctx;
        return AlertDialog(
          title: Text(l10n.giveUpQuestion),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Mascot(size: 90, mood: MascotMood.sad),
              if (timed) ...[
                const SizedBox(height: LammaSpace.sm),
                Text(
                  l10n.giveUpClockRuns,
                  style: LammaType.bodyMd.copyWith(color: ctx.colors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.cancel)),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l10n.giveUp)),
          ],
        );
      },
    );
    _giveUpDialog = null;
    if (ok == true) ref.read(playSessionProvider(args).notifier).giveUp();
  }

  @override
  Widget build(BuildContext context) {
    // Badges are told over the socket as soon as the play is counted, often before its
    // answer is back: the queue the result page drains has to be listening by then.
    ref.listen(badgeUnlockQueueProvider, (_, _) {});
    final status = ref.watch(playSessionProvider(args).select((s) => s.status));
    final c = context.colors;
    if (status == PlayStatus.error) {
      final error = ref.read(playSessionProvider(args)).error;
      // A premium pack the plan does not open: read as locked, or refused when its
      // Bingo card was asked for.
      if (error is PremiumLocked ||
          (error is ApiHttpError && error.code == ErrorCodes.premiumRequired)) {
        return LammaScaffold(
          appBar: const LammaAppBar(),
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(LammaSpace.xl),
              child: GlowCard(
                child: PremiumLockedPanel(
                  onOpened: () => ref
                    ..invalidate(quizDetailProvider(args.quizId))
                    ..invalidate(playSessionProvider(args)),
                ),
              ),
            ),
          ),
        );
      }
      if (error is TopicFinished) {
        final l10n = context.l10n;
        return LammaScaffold(
          appBar: const LammaAppBar(),
          body: Center(
            child: EmptyState(
              mood: MascotMood.happy,
              title: l10n.topicFinishedTitle,
              body: l10n.topicFinishedBody,
              actionLabel: l10n.otherTopics,
              onAction: () => context.pushReplacement(Routes.topics),
            ),
          ),
        );
      }
      return LammaScaffold(
        appBar: const LammaAppBar(),
        body: Center(
          child: Text(error == null ? context.l10n.errorGeneric : describeError(context, error)),
        ),
      );
    }
    final running = status != PlayStatus.loading && status != PlayStatus.ready;
    final Widget body;
    if (!running) {
      final card = ref.watch(playSessionProvider(args).select((s) => s.detail?.card));
      final mode = ref.watch(playSessionProvider(args).select((s) => s.mode));
      final rules = ref.watch(playSessionProvider(args).select((s) => s.effectiveRules));
      final difficulty = ref.watch(playSessionProvider(args).select((s) => s.difficulty));
      body = KeyedSubtree(
        key: const ValueKey('intro'),
        child: SafeArea(
          child: card == null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Mascot(size: 120, mood: MascotMood.thinking),
                      const SizedBox(height: LammaSpace.lg),
                      Text(
                        context.l10n.loading,
                        style: LammaType.titleMd.copyWith(color: c.textSecondary),
                      ),
                    ],
                  ),
                )
              : ModeIntroCard(
                  card: card,
                  mode: mode,
                  countdown: _count,
                  rules: rules,
                  difficulty: difficulty,
                  clockSeconds: ref.watch(playSessionProvider(args).select((s) => s.clockSeconds)),
                ),
        ),
      );
    } else {
      final format = ref.watch(
        playSessionProvider(args).select((s) => s.detail?.card.format ?? QuizFormat.unknown),
      );
      final paged = ref.watch(playSessionProvider(args).select((s) => s.isPaged));
      final pins = ref.watch(playSessionProvider(args).select((s) => s.isPinGame));
      final lang = ref.watch(
        playSessionProvider(args).select((s) => s.detail?.card.lang ?? 'ar-EG'),
      );
      final needsTyped = ref.watch(playSessionProvider(args).select(_needsTypedDock));
      final giveUpAllowed = ref.watch(
        playSessionProvider(args).select((s) => s.rules.giveUpAllowed),
      );
      body = KeyedSubtree(
        key: const ValueKey('play'),
        child: SafeArea(
          // A quiz that waits carries its answer panel down to the edge of the screen.
          bottom: !paged && !pins,
          child: Column(
            children: [
              _Hud(args: args, onClose: giveUpAllowed ? _confirmGiveUp : null),
              Expanded(
                child: Directionality(
                  textDirection: AppLocale.directionFor(lang),
                  child: FormatRenderer(format: format, paged: paged, pins: pins, args: args),
                ),
              ),
              if (needsTyped) _TypedDock(args: args),
            ],
          ),
        ),
      );
    }
    return PopScope(
      canPop: !running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmGiveUp();
      },
      child: LammaScaffold(
        body: PlayKeys(
          scorePill: _scorePill,
          child: FlipSwitcher(duration: Motion.bouncy, child: body),
        ),
      ),
    );
  }

  /// The dock serves the list formats, where one field answers any open row; a paged
  /// quiz types on the question's card.
  static bool _needsTypedDock(PlaySessionState s) {
    if (s.isPaged) return false;
    final f = s.detail?.card.format;
    return f == QuizFormat.classic || f == QuizFormat.pictureBox;
  }
}

class _Hud extends ConsumerWidget {
  const _Hud({required this.args, this.onClose});

  final PlayArgs args;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final s = ref.watch(
      playSessionProvider(args).select(
        (s) => (
          s.answeredCount,
          s.items.length,
          s.streak,
          s.livesLeft,
          s.rules.minefield.lives,
          s.deadline,
          s.localScore,
          (s.clockSeconds ?? 0) * 1000,
          s.isWagerMode,
          s.pendingWager,
          s.clockFrozenAt,
        ),
      ),
    );
    final (done, total, streak, lives, maxLives, deadline, score, totalMs, wager, pending, frozen) =
        s;
    final roomy = MediaQuery.sizeOf(context).width >= 360;
    return Padding(
      // The close button carries its own 8 pt of padding; the score side gets the full gutter.
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, LammaSpace.gutter, 4),
      child: Row(
        children: [
          IconButton(
            onPressed: onClose,
            tooltip: context.l10n.quitPlayTooltip,
            icon: Icon(LammaIcons.close, color: c.textSecondary),
          ),
          TimerRing(
            deadline: deadline,
            totalMs: totalMs,
            frozenAt: frozen,
            onExpired: () => ref.read(playSessionProvider(args).notifier).onTimeUp(),
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: ProgressPill(done: done, total: total),
          ),
          const SizedBox(width: LammaSpace.md),
          if (roomy) ...[MascotPeek(args: args), const SizedBox(width: LammaSpace.sm)],
          if (lives != null) ...[
            LivesHearts(lives: lives, max: maxLives),
            const SizedBox(width: 10),
          ],
          if (wager && pending != null) ...[
            EmojiText('🎰 $pending', style: LammaType.labelLg.copyWith(color: c.coinText)),
            const SizedBox(width: 10),
          ],
          StreakFlame(streak: streak),
          const SizedBox(width: 10),
          ScorePill(key: PlayKeys.maybeOf(context)?.scorePill, score: score),
        ],
      ),
    );
  }
}

class _TypedDock extends ConsumerWidget {
  const _TypedDock({required this.args});

  final PlayArgs args;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors;
    final notifier = ref.read(playSessionProvider(args).notifier);
    final explicit = ref.watch(
      playSessionProvider(args).select((s) => s.rules.minefield.enabled || s.rules.suddenDeath),
    );
    final lang = ref.watch(playSessionProvider(args).select((s) => s.detail?.card.lang ?? 'ar-EG'));
    final handwriting =
        ref.watch(flagProvider(FlagKeys.handwritingInput)) &&
        ref.watch(
          playSessionProvider(
            args,
          ).select((s) => s.doc?.settings.allowedInputs.contains(InputKind.handwriting) ?? false),
        );
    final voice =
        ref.watch(flagProvider(FlagKeys.voiceInput)) &&
        ref.watch(
          playSessionProvider(args)
              .select((s) => s.doc?.settings.allowedInputs.contains(InputKind.voice) ?? false),
        );
    final hint = ref.watch(
      playSessionProvider(args).select((s) {
        if (!s.hintsAllowed) return null;
        final cur = s.isPaged ? s.currentItem : null;
        return cur != null && s.hintsRevealed.contains(cur.id) ? cur.hint : null;
      }),
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      decoration: BoxDecoration(
        color: c.canvas,
        border: Border(top: BorderSide(color: c.outline)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EmojiText('💡 $hint', style: LammaType.labelLg.copyWith(color: c.saffronText)),
            ),
          Row(
            children: [
              Expanded(
                child: TypedAnswerField(
                  textDirection: AppLocale.directionFor(lang),
                  onText: (text) => notifier.answerTyped(text),
                  onSubmitMiss: explicit ? notifier.submitTypedMiss : null,
                  onPending: notifier.setPendingText,
                ),
              ),
              if (handwriting)
                IconButton.filledTonal(
                  tooltip: context.l10n.answerByHand,
                  icon: const Icon(LammaIcons.draw),
                  onPressed: () => showHandwritingInput(
                    context,
                    lang: lang,
                    quizId: args.quizId,
                    onCandidate: notifier.answerTyped,
                  ),
                ),
              if (voice)
                IconButton.filledTonal(
                  tooltip: context.l10n.answerByVoice,
                  icon: const Icon(LammaIcons.mic),
                  onPressed: () => showVoiceInput(
                    context,
                    lang: lang,
                    quizId: args.quizId,
                    onCandidate: notifier.answerTyped,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
