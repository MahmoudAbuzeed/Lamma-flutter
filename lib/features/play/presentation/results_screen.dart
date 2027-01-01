import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:lamma_contracts/lamma_contracts.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/router/routes.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import '../../dares/presentation/dare_widgets.dart';
import '../../games/domain/game.dart';
import '../../games/presentation/game_look.dart';
import '../../progress/data/progress_repository.dart';
import '../../progress/domain/progress.dart';
import '../../quiz/data/quiz_repository.dart';
import '../../quiz/domain/quiz_document.dart';
import '../../quiz/domain/quiz_enums.dart';
import '../../share/presentation/result_card.dart';
import '../../topics/presentation/topic_progress.dart';
import '../data/play_outbox.dart';
import '../domain/play_models.dart';
import '../engine/play_session.dart';
import '../engine/play_session_state.dart';
import '../renderers/pin_words.dart';
import 'play_screen.dart';
import 'review_answer_text.dart';

class ResultsScreen extends ConsumerStatefulWidget {
  const ResultsScreen({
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
  final String? difficulty;
  final String? answers;

  /// The code of the dare this round belongs to.
  final String? dare;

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
    answerWay: AnswerWay.fromWire(widget.answers),
    dare: widget.dare,
  );
  bool _celebrated = false;

  /// Nour lands in the result's mood a frame after it arrives, so the change pops.
  MascotMood _mood = MascotMood.thinking;

  /// Badges this play unlocked, kept on the page once their reveal has been seen.
  List<Map<String, dynamic>> _badges = const [];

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
    if (badges.isNotEmpty) setState(() => _badges = [..._badges, ...badges]);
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
    // Leaving the app under one clock for the quiz keeps the play off the leaderboard.
    final unranked = s.leftApp && s.perItemTimeMs == null;
    final newBest =
        !unranked && result != null && result.score > 0 && result.score > (prevBest ?? 0);
    final mood = result == null ? MascotMood.thinking : _mood;
    final missions = result?.progress?.completedMissions ?? const <Map<String, dynamic>>[];
    // The play names a mission by its slug only; its title is with the day's missions.
    final missionTitles = missions.isEmpty
        ? const <String, String>{}
        : {
            for (final m in ref.watch(dailyProvider).value?.missions ?? const <Mission>[])
              if (m.title.isNotEmpty) m.slug: m.title,
          };
    final delta = result?.progress;
    final levelGained = delta?.level == null
        ? null
        : delta!.levelReached(latest: ref.watch(progressProvider).value?.level);
    final isTopic = s.detail?.card.isBank ?? false;
    final game = GameKey.ofTags(s.detail?.card.tags ?? const []);
    // Where the topic stands once this round is counted; absent until the play has landed.
    final bank = result?.bank;
    final topicDone = bank?.finished ?? false;
    return LammaScaffold(
      ambient: true,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(LammaSpace.gutter),
                children: [
                  _ScorePane(
                    mood: mood,
                    score: result?.score ?? s.localScore,
                    result: result,
                    submitting: s.status == PlayStatus.submitting,
                    difficulty: s.difficulty,
                    newBest: newBest,
                    levelGained: levelGained,
                    onStar: (_) => ref.read(sfxServiceProvider).play(Sfx.correctShort, volume: 0.7),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: LammaSpace.md),
                    if (widget.dare case final code?) ...[
                      DareOutcomeCard(code: code),
                      const SizedBox(height: LammaSpace.md),
                    ],
                    SendRound(
                      playId: result.playId,
                      board: false,
                      canDare: result.canDare,
                      share: () => _picture(s, result, game),
                      link: () async => '${Env.appLinkBase}/quiz/${widget.quizId}',
                    ),
                  ],
                  // A game goes on for as long as the player likes: it has no end to get to.
                  if (bank != null && game == null) ...[
                    const SizedBox(height: LammaSpace.md),
                    StaggerIn(
                      index: 2,
                      child: TopicProgressCard(
                        bank: bank,
                        onOtherTopics: () => context.pushReplacement(Routes.topics),
                      ),
                    ),
                  ],
                  if (missions.isNotEmpty) ...[
                    const SizedBox(height: LammaSpace.md),
                    for (final (i, m) in missions.indexed)
                      StaggerIn(
                        index: 2,
                        child: Padding(
                          padding: EdgeInsets.only(top: i == 0 ? 0 : LammaSpace.sm),
                          child: _MissionDone(mission: m, title: missionTitles[m['slug']]),
                        ),
                      ),
                  ],
                  if (_badges.isNotEmpty) ...[
                    const SizedBox(height: LammaSpace.md),
                    for (final (i, b) in _badges.indexed)
                      Padding(
                        padding: EdgeInsets.only(top: i == 0 ? 0 : LammaSpace.sm),
                        child: _BadgeRow(badge: b),
                      ),
                  ],
                  if (isGuest) ...[
                    const SizedBox(height: LammaSpace.md),
                    SignInBanner(body: l10n.guestNudge),
                  ],
                  if (unranked) ...[
                    const SizedBox(height: LammaSpace.md),
                    GlowCard(
                      padding: const EdgeInsets.all(LammaSpace.md),
                      child: Row(
                        children: [
                          Icon(LammaIcons.eyeOff, size: LammaIconSize.lg, color: c.textSecondary),
                          const SizedBox(width: LammaSpace.md),
                          Expanded(
                            child: Text(
                              l10n.leftAppUnranked,
                              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (s.queued) ...[
                    const SizedBox(height: LammaSpace.md),
                    GlowCard(
                      padding: const EdgeInsets.all(LammaSpace.md),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              const LammaEmoji('📮', size: LammaIconSize.xl),
                              const SizedBox(width: LammaSpace.md),
                              Expanded(
                                child: Text(
                                  l10n.playQueued,
                                  style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: LammaSpace.sm),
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
                    const SizedBox(height: LammaSpace.md),
                    GlowCard(
                      padding: const EdgeInsets.all(LammaSpace.md),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Icon(LammaIcons.warning, size: LammaIconSize.lg, color: c.wrong),
                              const SizedBox(width: LammaSpace.md),
                              Expanded(
                                child: Text(
                                  describeError(context, s.error!),
                                  style: LammaType.bodyMd.copyWith(color: c.wrong),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: LammaSpace.sm),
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
                  const SizedBox(height: LammaSpace.xl),
                  for (final (i, item) in _reviewOrder(s))
                    StaggerIn(
                      index: 3 + i,
                      child: s.isPinGame
                          ? _pinRow(context, s, i, item)
                          : _ReviewRow(
                              index: i,
                              prompt: item.prompt.text ?? '',
                              // Ten "whose flag is this?" rows read the same; the picture tells them apart.
                              pictureUrl: s.detail
                                  ?.preloadFor(
                                    item.prompt.kind == PromptKind.image
                                        ? item.prompt.mediaId
                                        : item.mediaId,
                                  )
                                  ?.thumbPicture,
                              answerText: ReviewAnswerText(
                                item: item,
                                doc: s.doc,
                                trueLabel: l10n.answerTrue,
                                falseLabel: l10n.answerFalse,
                                position: l10n.orderPosition,
                              ),
                              answer: s.answers[item.id],
                              server: result?.forItem(item.id),
                              // The mode may keep answers hidden at the end.
                              onReveal: s.rules.revealAtEnd && s.answers[item.id] == null
                                  ? () => ref
                                        .read(playSessionProvider(args).notifier)
                                        .revealOf(item.id)
                                  : null,
                              onDispute:
                                  item.input.kind.isText &&
                                      s.answers[item.id] != null &&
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
              padding: const EdgeInsets.fromLTRB(
                LammaSpace.gutter,
                LammaSpace.sm,
                LammaSpace.gutter,
                LammaSpace.md,
              ),
              child: Row(
                children: [
                  // A finished topic has no round left to deal, and a dare is played once.
                  if (!topicDone && widget.dare == null) ...[
                    Expanded(
                      child: LammaButton(
                        label: isTopic ? l10n.nextRound : l10n.playAgain,
                        icon: Icon(isTopic ? LammaIcons.arrowForward : LammaIcons.replay),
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
                              answers: widget.answers,
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                  ],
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

  SoloShare _picture(PlaySessionState s, PlayResult r, GameKey? game) => SoloShare(
    title: game?.title(context.l10n) ?? s.detail?.card.title ?? '',
    emoji: game?.emoji ?? s.mode?.emoji ?? '⭐',
    score: r.score,
    correct: r.correct,
    total: r.total,
    marks: [for (final item in s.items) r.forItem(item.id)?.isCorrect ?? false],
  );

  /// A place on the globe is reviewed by its name and how far the pin was from it.
  Widget _pinRow(BuildContext context, PlaySessionState s, int index, QuizItem item) {
    final l10n = context.l10n;
    final answer = s.answers[item.id];
    final server = s.result?.forItem(item.id);
    final place = server?.explanation ?? answer?.explanation ?? '';
    return _ReviewRow(
      index: index,
      prompt: place,
      pictureUrl: s.detail?.preloadFor(item.prompt.mediaId)?.thumbPicture,
      answerText: ReviewAnswerText(
        item: item,
        doc: s.doc,
        trueLabel: l10n.answerTrue,
        falseLabel: l10n.answerFalse,
        position: l10n.orderPosition,
      ),
      answer: answer,
      server: server,
      note: answer == null
          ? null
          : pinDistanceLine(l10n, pinDistanceKm(answer.payload, server?.reveal ?? answer.reveal)),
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

/// The items as reviewed. An ORDER_UP quiz is listed in the right order once the server has
/// said it, so the review reads as the answer; anything else keeps the order it was played in.
Iterable<(int, QuizItem)> _reviewOrder(PlaySessionState s) {
  final result = s.result;
  if (s.detail?.card.format != QuizFormat.orderUp || result == null) return s.items.indexed;
  int at(QuizItem item) => result.forItem(item.id)?.reveal?.orderIndex ?? 1 << 20;
  return ([...s.items]..sort((a, b) => at(a).compareTo(at(b)))).indexed;
}

const PaneHue _hue = PaneHue.night;
const double _panePad = LammaSpace.lg + LammaSpace.xs;

/// The hero of the screen, and its one lit pane: Nour, the stars, the score and what the play
/// earned.
class _ScorePane extends StatelessWidget {
  const _ScorePane({
    required this.mood,
    required this.score,
    required this.result,
    required this.submitting,
    required this.difficulty,
    required this.newBest,
    required this.onStar,
    this.levelGained,
  });

  final MascotMood mood;
  final int score;

  /// The level this play took the player to, when it crossed into a new one.
  final int? levelGained;

  /// Null until the server has scored the play.
  final PlayResult? result;
  final bool submitting;
  final DifficultyLevel? difficulty;
  final bool newBest;
  final void Function(int index) onStar;

  static const double _stars = 36;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    final r = result;
    final level = difficulty;
    final levelGained = this.levelGained;
    final perfect = r?.isPerfect ?? false;
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: const EdgeInsets.all(_panePad),
      // Behind Nour.
      glowAt: const Alignment(0, -0.6),
      child: Column(
        children: [
          Mascot(size: 104, mood: mood),
          const SizedBox(height: LammaSpace.sm),
          // Held open while the play is scored, so the score does not jump when they land.
          SizedBox(
            height: _stars,
            child: r == null
                ? null
                // StarRating draws its empty slots in the theme's outline, which is dark in the
                // light theme; the pane is dark in both.
                : Theme(
                    data: Theme.of(context).copyWith(extensions: const [LammaColors.dark]),
                    child: StarRating(
                      stars: starsFor(r.correct, r.total),
                      size: _stars,
                      onStar: onStar,
                    ),
                  ),
          ),
          const SizedBox(height: LammaSpace.xs),
          CountUp(
            value: score,
            style: LammaType.numberScore.copyWith(color: pane.on),
          ),
          const SizedBox(height: LammaSpace.xs),
          Text(
            r == null
                ? (submitting ? l10n.loading : '')
                : (perfect ? l10n.perfect : l10n.scoreOf(r.correct, r.total)),
            textAlign: TextAlign.center,
            style: (perfect ? LammaType.displaySm : LammaType.titleMd).copyWith(
              color: perfect ? pane.on : pane.onMuted,
            ),
          ),
          if (level != null || newBest) ...[
            const SizedBox(height: LammaSpace.md),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: LammaSpace.sm,
              runSpacing: LammaSpace.sm,
              children: [
                if (level != null)
                  _PaneChip(
                    pane: pane,
                    picture: LevelMark(level.choice, color: pane.on, size: LammaIconSize.xs),
                    label: level.label(l10n),
                  ),
                if (newBest)
                  PopIn(
                    delay: Motion.celebrate,
                    child: _PaneChip(
                      pane: pane,
                      picture: const LammaEmoji('🏆', size: LammaIconSize.sm),
                      label: l10n.newBest,
                    ),
                  ),
              ],
            ),
          ],
          if (r != null) ...[
            const SizedBox(height: LammaSpace.lg),
            Divider(height: 1, thickness: 1, color: pane.onFaint),
            const SizedBox(height: LammaSpace.lg),
            StaggerIn(
              index: 1,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Reward(
                    kind: StatKind.streak,
                    value: r.bestStreak,
                    label: l10n.streak,
                    pane: pane,
                  ),
                  _Reward(
                    kind: StatKind.xp,
                    value: r.xpAwarded,
                    format: (n) => '+$n',
                    label: l10n.xp,
                    pane: pane,
                  ),
                  _Reward(
                    kind: StatKind.trophy,
                    value: r.rank,
                    format: (n) => '#$n',
                    label: l10n.leaderboard,
                    pane: pane,
                  ),
                ],
              ),
            ),
            if (levelGained != null) ...[
              const SizedBox(height: LammaSpace.lg),
              PopIn(
                delay: Motion.celebrate,
                child: _LevelUp(level: levelGained, pane: pane),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// One thing the play earned: its picture and the number rolling up to it, over a label.
class _Reward extends StatelessWidget {
  const _Reward({
    required this.kind,
    required this.value,
    required this.label,
    required this.pane,
    this.format,
  });

  final StatKind kind;

  /// Null shows a dash (a play that does not rank).
  final int? value;
  final String label;
  final PanePalette pane;
  final String Function(int value)? format;

  @override
  Widget build(BuildContext context) {
    final v = value;
    final text = format ?? (int n) => '$n';
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (v == null)
            StatChip(kind, '—', color: pane.on)
          else
            // Rolls like CountUp, through the chip's own tabular text.
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: v.toDouble()),
              duration: context.motion.structure ? Motion.slow : Duration.zero,
              curve: Motion.expo,
              builder: (context, t, _) => StatChip(kind, text(t.round()), color: pane.on),
            ),
          const SizedBox(height: 2),
          Text(
            label,
            style: LammaType.labelSm.copyWith(color: pane.onMuted),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _LevelUp extends StatelessWidget {
  const _LevelUp({required this.level, required this.pane});

  final int level;
  final PanePalette pane;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: pane.onFaint,
        shape: LammaShape.squircle(LammaRadius.inner(LammaRadius.xl, _panePad)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
        child: Row(
          children: [
            const LammaEmoji('🚀', size: LammaIconSize.xl),
            const SizedBox(width: LammaSpace.md),
            Expanded(
              child: Text(
                l10n.levelUp,
                style: LammaType.titleMd.copyWith(color: pane.on),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: LammaSpace.sm),
            // It can rise once more while the page is up, when a badge's reward lands.
            AnimatedSwitcher(
              duration: context.motion.structure ? Motion.base : Duration.zero,
              child: Text(
                l10n.levelN(level),
                key: ValueKey(level),
                style: LammaType.statMd.copyWith(color: pane.on),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A frosted capsule on the pane: a picture and a few words.
class _PaneChip extends StatelessWidget {
  const _PaneChip({required this.pane, required this.picture, required this.label});

  final PanePalette pane;
  final Widget picture;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          LammaSpace.sm,
          LammaSpace.xs,
          LammaSpace.md,
          LammaSpace.xs,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            picture,
            const SizedBox(width: LammaSpace.xs),
            Flexible(
              child: Text(
                label,
                style: LammaType.labelLg.copyWith(color: pane.on),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The square behind a row's picture.
class _ArtTile extends StatelessWidget {
  const _ArtTile({required this.emoji, this.color});

  final String emoji;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: ShapeDecoration(
        color: color ?? context.colors.surfaceGlass,
        shape: LammaShape.squircle(LammaRadius.sm),
      ),
      child: LammaEmoji(emoji, size: 28),
    );
  }
}

/// A mission this play completed, with what it paid.
class _MissionDone extends StatelessWidget {
  const _MissionDone({required this.mission, this.title});

  /// `{ slug, rewardXp, rewardCoins }`.
  final Map<String, dynamic> mission;

  /// The mission's title; without it the row says only that a mission is done.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final slug = '${mission['slug']}';
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          _ArtTile(
            emoji: Mission(id: slug, slug: slug).emoji,
            color: c.correctSoft,
          ),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Text(
              title ?? context.l10n.missionCompleted,
              style: LammaType.titleMd.copyWith(color: c.textPrimary),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              StatChip(StatKind.xp, '+${mission['rewardXp'] ?? 0}', small: true),
              const SizedBox(height: LammaSpace.xs),
              StatChip(StatKind.coins, '+${mission['rewardCoins'] ?? 0}', small: true),
            ],
          ),
          const SizedBox(width: LammaSpace.md),
          Icon(LammaIcons.checkCircle, size: LammaIconSize.lg, color: c.correct),
        ],
      ),
    );
  }
}

/// A badge this play unlocked.
class _BadgeRow extends StatelessWidget {
  const _BadgeRow({required this.badge});

  final Map<String, dynamic> badge;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final description = badge['description']?.toString() ?? '';
    return GlowCard(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: LammaSpace.sm),
      child: Row(
        children: [
          _ArtTile(emoji: badgeArt(badge['icon']?.toString())),
          const SizedBox(width: LammaSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  badge['name']?.toString() ?? '',
                  style: LammaType.titleMd.copyWith(color: c.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (description.isNotEmpty)
                  Text(
                    description,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.sm),
          StatChip(StatKind.xp, '+${badge['xpReward'] ?? 0}', small: true),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({
    required this.index,
    required this.prompt,
    required this.answerText,
    required this.answer,
    required this.server,
    this.pictureUrl,
    this.onDispute,
    this.onReveal,
    this.note,
  });

  static const double _thumb = 44;

  final int index;
  final String prompt;

  /// The question's picture, small, when it has one.
  final String? pictureUrl;
  final ReviewAnswerText answerText;
  final ItemAnswer? answer;
  final PerItemResult? server;
  final VoidCallback? onDispute;

  /// Said under [prompt] in place of the answers and the fact, right or wrong.
  final String? note;

  /// Fetches the right answer of a question left open.
  final Future<Reveal?> Function()? onReveal;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    // The server marks a question left open as wrong; it reads as skipped, not missed.
    final skipped = answer == null;
    final correct = skipped ? null : server?.isCorrect ?? answer?.correct;
    final reveal = server?.reveal ?? answer?.reveal;
    final yours = answerText.given(answer?.payload);
    final revealText = answerText.right(reveal);
    return Padding(
      padding: const EdgeInsets.only(bottom: LammaSpace.sm),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md, vertical: 10),
        // Every row is at least a tap target tall, so short rows line up.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: kMinInteractiveDimension),
          child: Row(
            children: [
              PopIn(
                delay: Motion.stagger(index),
                child: switch (correct) {
                  true => Icon(LammaIcons.checkCircle, size: LammaIconSize.lg, color: c.correct),
                  false => Icon(LammaIcons.cancelCircle, size: LammaIconSize.lg, color: c.wrong),
                  null => Icon(LammaIcons.radioOff, size: LammaIconSize.lg, color: c.textMuted),
                },
              ),
              const SizedBox(width: LammaSpace.md),
              if (pictureUrl case final url?) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(LammaRadius.sm),
                  child: NetPicture(url, width: _thumb, height: _thumb),
                ),
                const SizedBox(width: LammaSpace.sm),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (prompt.isNotEmpty || pictureUrl == null)
                      EmojiText(
                        prompt.isEmpty ? '…' : prompt,
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    if (note case final line?)
                      Text(line, style: LammaType.labelMd.copyWith(color: c.textSecondary)),
                    if (note == null && correct != true && revealText != null)
                      _AnswerLine(
                        icon: LammaIcons.target,
                        text: revealText,
                        style: LammaType.labelLg.copyWith(color: c.correct),
                      ),
                    if (note == null && correct == false && yours != null)
                      _AnswerLine(
                        icon: LammaIcons.edit,
                        text: yours,
                        style: LammaType.labelMd.copyWith(color: c.wrong),
                      ),
                    if (skipped)
                      _AnswerLine(
                        icon: LammaIcons.remove,
                        text: l10n.youSkipped,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                      ),
                    if (skipped && revealText == null && onReveal != null)
                      _RevealOnTap(fetch: onReveal!, answerText: answerText),
                    if (note == null &&
                        server?.explanation != null &&
                        server!.explanation!.isNotEmpty)
                      Text(
                        server!.explanation!,
                        style: LammaType.bodySm.copyWith(color: c.textSecondary),
                      ),
                    // Worded, not a lone gavel: an icon alone does not say what it does.
                    if (onDispute != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: onDispute,
                          icon: const Icon(LammaIcons.gavel, size: LammaIconSize.sm),
                          label: Text(l10n.disputeAnswer),
                          style: TextButton.styleFrom(
                            foregroundColor: c.textSecondary,
                            textStyle: LammaType.labelMd,
                            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (server != null) ...[
                const SizedBox(width: LammaSpace.sm),
                Text(
                  // A HARD wrong penalty is negative; never "+-250".
                  server!.points < 0 ? '${server!.points}' : '+${server!.points}',
                  style: LammaType.statMd.copyWith(
                    color: server!.points > 0 ? c.saffronText : c.textMuted,
                  ),
                  textDirection: TextDirection.ltr,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// "Show the answer" under a question left open, then the answer once the server sends it.
class _RevealOnTap extends StatefulWidget {
  const _RevealOnTap({required this.fetch, required this.answerText});

  final Future<Reveal?> Function() fetch;
  final ReviewAnswerText answerText;

  @override
  State<_RevealOnTap> createState() => _RevealOnTapState();
}

class _RevealOnTapState extends State<_RevealOnTap> {
  bool _loading = false;
  String? _answer;
  bool _failed = false;

  Future<void> _show() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final reveal = await widget.fetch();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _answer = widget.answerText.right(reveal);
      _failed = _answer == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final answer = _answer;
    if (answer != null) {
      return _AnswerLine(
        icon: LammaIcons.target,
        text: answer,
        style: LammaType.labelLg.copyWith(color: c.correct),
      );
    }
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: _loading ? null : _show,
        icon: _loading
            ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(LammaIcons.eye, size: LammaIconSize.sm),
        label: Text(_failed ? l10n.retry : l10n.showAnswer),
        style: TextButton.styleFrom(
          foregroundColor: c.saffronText,
          textStyle: LammaType.labelMd,
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xs),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

/// The right answer, or the one given: a small icon and the text in the same colour.
class _AnswerLine extends StatelessWidget {
  const _AnswerLine({required this.icon, required this.text, required this.style});

  final IconData icon;
  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(top: 2, end: LammaSpace.xs),
          child: Icon(icon, size: LammaIconSize.xs, color: style.color),
        ),
        Expanded(child: EmojiText(text, style: style)),
      ],
    );
  }
}

/// Full-screen badge card: a sealed pane turns over to the badge, then confetti.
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
    final pane = context.pane(_hue);
    return FlipCard(
      flipped: _flipped,
      duration: Motion.slow,
      front: GlassPane(
        hue: _hue,
        hero: true,
        radius: LammaRadius.xl,
        padding: const EdgeInsets.all(LammaSpace.xl),
        glowAt: Alignment.center,
        child: SizedBox(
          height: 220,
          child: Center(
            child: Text(
              '?',
              style: LammaType.displayXl.copyWith(color: pane.on),
              textDirection: TextDirection.ltr,
            ),
          ),
        ),
      ),
      back: GlowCard(
        glow: GlowLevel.hero,
        radius: LammaRadius.xl,
        padding: const EdgeInsets.all(LammaSpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LammaEmoji(badgeArt(badge['icon']?.toString()), size: 72),
            const SizedBox(height: LammaSpace.sm),
            Text(
              badge['name']?.toString() ?? '',
              style: LammaType.displayMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.xs),
            Text(
              badge['description']?.toString() ?? '',
              style: LammaType.bodyMd.copyWith(color: c.textSecondary),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: LammaSpace.sm),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 1; i <= ((badge['maxLevel'] as num?)?.toInt() ?? 1); i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(
                      LammaIcons.dot,
                      size: 10,
                      color: i <= ((badge['level'] as num?)?.toInt() ?? 1)
                          ? c.saffron
                          : c.outlineStrong,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: LammaSpace.md),
            StatChip(StatKind.xp, '+${badge['xpReward'] ?? 0}'),
            const SizedBox(height: LammaSpace.lg),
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
