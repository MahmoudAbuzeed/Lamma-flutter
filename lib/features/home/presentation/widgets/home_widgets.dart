import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/providers/core_providers.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/audio/haptics_service.dart';
import '../../../../shared/audio/sfx_service.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../progress/domain/progress.dart';
import '../../../quiz/domain/quiz_card.dart';

/// Streak flame chip; pulses amber when today's play is still missing.
class StreakChip extends StatelessWidget {
  const StreakChip({required this.streak, super.key, this.onTap});

  final Streak? streak;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final count = streak?.currentStreak ?? 0;
    final atRisk = streak?.atRisk ?? false;
    final lit = (streak?.playedToday ?? false) || count > 0;
    return Squishy(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: ShapeDecoration(
          color: atRisk ? c.timerWarn.withValues(alpha: 0.18) : c.surface,
          shape: StadiumBorder(side: BorderSide(color: atRisk ? c.timerWarn : c.outline)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(lit ? '🔥' : '🕯️', style: const TextStyle(fontSize: 16)),
            const SizedBox(width: 4),
            PopIn(
              key: ValueKey(count),
              child: Text('$count', style: LammaType.titleMd.copyWith(color: c.textPrimary)),
            ),
            if ((streak?.freezesAvailable ?? 0) > 0) ...[
              const SizedBox(width: 6),
              for (var i = 0; i < streak!.freezesAvailable; i++)
                const Text('❄️', style: TextStyle(fontSize: 11)),
            ],
          ],
        ),
      ),
    );
  }
}

/// Countdown text to a UTC instant, rebuilding only itself once a second.
class Countdown extends StatefulWidget {
  const Countdown({required this.until, super.key, this.style});

  final DateTime until;
  final TextStyle? style;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.until.difference(DateTime.now().toUtc());
    final total = d.isNegative ? Duration.zero : d;
    String two(int n) => n.toString().padLeft(2, '0');
    if (total.inDays >= 1) {
      return Text(
        context.l10n.countdownDays(total.inDays, total.inHours % 24),
        style: widget.style,
      );
    }
    return Text(
      '${two(total.inHours)}:${two(total.inMinutes % 60)}:${two(total.inSeconds % 60)}',
      style: widget.style,
      textDirection: TextDirection.ltr,
    );
  }
}

/// The hero of Home: today's quiz with the reset countdown.
class DailyDoseHero extends StatelessWidget {
  const DailyDoseHero({required this.daily, super.key, this.loading = false});

  final Daily? daily;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    final quiz = daily?.quiz;
    final played = daily?.isPlayed ?? false;
    return GlowCard(
      glow: GlowLevel.hero,
      padding: const EdgeInsets.all(16),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [c.surfaceRaised, c.surface],
      ),
      onTap: quiz == null
          ? null
          : () => context.push(Routes.quiz(quiz.id, context: 'DAILY', modeId: daily?.modeId)),
      child: Row(
        children: [
          Mascot(size: 84, mood: played ? MascotMood.celebrate : MascotMood.happy),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '🏮 ${l10n.dailyTitle}',
                        style: LammaType.labelLg.copyWith(color: c.saffronText),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: LammaSpace.sm),
                    if (daily != null)
                      Countdown(
                        until: daily!.resetsAt,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    quiz?.title ?? (loading ? '…' : l10n.comingSoon),
                    textDirection: quiz == null ? null : AppLocale.directionFor(quiz.lang),
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 6),
                if (quiz != null)
                  Text(
                    '${quiz.format.emoji} ${l10n.items(quiz.itemCount)} · ${quiz.minutes}′',
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                  ),
                if (played)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_rounded, size: 16, color: c.correct),
                        const SizedBox(width: 4),
                        Text(
                          '${daily!.played?['score'] ?? ''}',
                          style: LammaType.labelLg.copyWith(color: c.correct),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's dose, sealed the first time it is seen each day: the card sits face-down for a
/// beat (or until tapped), then turns over to [DailyDoseHero]. Later visits, played days and
/// reduced motion show the hero at once.
class DailyDoseReveal extends ConsumerStatefulWidget {
  const DailyDoseReveal({
    required this.daily,
    super.key,
    this.loading = false,
    this.openAfter = const Duration(milliseconds: 600),
  });

  final Daily? daily;
  final bool loading;

  /// How long the sealed card waits before turning on its own.
  final Duration openAfter;

  @override
  ConsumerState<DailyDoseReveal> createState() => _DailyDoseRevealState();
}

class _DailyDoseRevealState extends ConsumerState<DailyDoseReveal> {
  String? _decidedFor;
  bool _sealed = false;
  bool _everSealed = false;
  Timer? _timer;

  static String _today() {
    final n = DateTime.now().toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${n.year}-${two(n.month)}-${two(n.day)}';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _decide();
  }

  @override
  void didUpdateWidget(DailyDoseReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    _decide();
  }

  // Runs once per day key; the first build usually has no daily yet.
  void _decide() {
    final d = widget.daily;
    if (d == null) return;
    final key = d.date ?? _today();
    if (_decidedFor == key) return;
    _decidedFor = key;
    final sealed =
        context.motion.decor &&
        d.quiz != null &&
        !d.isPlayed &&
        ref.read(prefsProvider).dailySeenDate != key;
    if (!sealed) return;
    _sealed = true;
    _everSealed = true;
    _timer?.cancel();
    _timer = Timer(widget.openAfter, _open);
  }

  void _open() {
    if (!mounted || !_sealed) return;
    _timer?.cancel();
    setState(() => _sealed = false);
    final key = _decidedFor;
    if (key != null) unawaited(ref.read(prefsProvider).setDailySeenDate(key));
  }

  void _opened(bool open) {
    if (!open) return;
    unawaited(ref.read(sfxServiceProvider).play(Sfx.reveal, volume: 0.7));
    ref.read(hapticsProvider).light();
    ref.read(analyticsProvider).track('daily_dose_reveal');
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hero = DailyDoseHero(daily: widget.daily, loading: widget.loading);
    if (!_everSealed) return hero;
    return FlipCard(
      flipped: !_sealed,
      duration: Motion.slow,
      onFlipped: _opened,
      front: _SealedDose(onTap: _open),
      back: hero,
    );
  }
}

/// The face-down dose: Nour peeking, "today's dose is ready", tap to open.
class _SealedDose extends StatelessWidget {
  const _SealedDose({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      glow: GlowLevel.hero,
      padding: const EdgeInsets.all(16),
      gradient: LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [c.saffron.withValues(alpha: 0.22), c.surface],
      ),
      onTap: onTap,
      child: Row(
        children: [
          const Mascot(size: 84, mood: MascotMood.wow),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🏮 ${l10n.dailyTitle}',
                  style: LammaType.labelLg.copyWith(color: c.saffronText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Text(
                  l10n.dailySealed,
                  style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(l10n.dailyOpen, style: LammaType.labelLg.copyWith(color: c.saffronText)),
                    const SizedBox(width: 4),
                    Icon(Icons.touch_app_rounded, size: 18, color: c.saffronText),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's missions; tapping one explains it and offers a way to play.
class MissionsStrip extends StatelessWidget {
  const MissionsStrip({required this.missions, required this.onPlay, super.key});

  final List<Mission> missions;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (missions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: l10n.missions, subtitle: l10n.missionsHint),
        const SizedBox(height: LammaSpace.sm),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            itemCount: missions.length,
            separatorBuilder: (_, _) => const SizedBox(width: LammaSpace.md),
            itemBuilder: (context, i) => StaggerIn(
              index: i,
              horizontal: true,
              child: MissionCard(
                mission: missions[i],
                onTap: () => showMissionSheet(context, missions[i], onPlay: onPlay),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

Future<void> showMissionSheet(
  BuildContext context,
  Mission mission, {
  required VoidCallback onPlay,
}) {
  final c = context.colors;
  final l10n = context.l10n;
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          LammaSpace.xl,
          LammaSpace.sm,
          LammaSpace.xl,
          LammaSpace.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(mission.emoji, style: const TextStyle(fontSize: 32)),
                const SizedBox(width: LammaSpace.md),
                Expanded(
                  child: Text(
                    mission.title,
                    style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  ),
                ),
                if (mission.done) Icon(Icons.check_circle_rounded, color: c.correct),
              ],
            ),
            const SizedBox(height: LammaSpace.lg),
            ClipRRect(
              borderRadius: BorderRadius.circular(LammaRadius.xs),
              child: LinearProgressIndicator(
                value: mission.fraction,
                minHeight: 8,
                color: mission.done ? c.correct : c.saffron,
                backgroundColor: c.outline,
              ),
            ),
            const SizedBox(height: LammaSpace.sm),
            Row(
              children: [
                Text(
                  '${mission.done ? mission.target : mission.progress.toInt()} / ${mission.target}',
                  style: LammaType.labelLg.copyWith(color: c.textSecondary),
                  textDirection: TextDirection.ltr,
                ),
                const Spacer(),
                Text('✨ ${mission.rewardXp}', style: LammaType.labelLg.copyWith(color: c.xp)),
                const SizedBox(width: LammaSpace.md),
                Text(
                  '🪙 ${mission.rewardCoins}',
                  style: LammaType.labelLg.copyWith(color: c.coinText),
                ),
              ],
            ),
            if (!mission.done) ...[
              const SizedBox(height: LammaSpace.xl),
              LammaButton(
                label: l10n.playCta,
                icon: const Icon(Icons.play_arrow_rounded),
                onPressed: () {
                  Navigator.of(sheet).pop();
                  onPlay();
                },
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class MissionCard extends StatelessWidget {
  const MissionCard({required this.mission, super.key, this.onTap});

  final Mission mission;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = mission.done;
    return SizedBox(
      width: 200,
      child: GlowCard(
        glow: done ? GlowLevel.soft : GlowLevel.none,
        accent: c.correct,
        onTap: onTap,
        padding: const EdgeInsets.all(LammaSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(mission.emoji, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    mission.title,
                    style: LammaType.labelLg.copyWith(color: c.textPrimary),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Spacer(),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: mission.fraction,
                minHeight: 6,
                color: done ? c.correct : c.saffron,
                backgroundColor: c.outline,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text('✨ ${mission.rewardXp}', style: LammaType.labelSm.copyWith(color: c.xp)),
                const SizedBox(width: 8),
                Text(
                  '🪙 ${mission.rewardCoins}',
                  style: LammaType.labelSm.copyWith(color: c.coinText),
                ),
                const Spacer(),
                if (done) Icon(Icons.check_circle_rounded, size: 16, color: c.correct),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Small helper so rails can take either a feed slice or null while loading.
List<QuizCard>? sliceOrNull(AsyncValue<List<QuizCard>> v) => v.value;
