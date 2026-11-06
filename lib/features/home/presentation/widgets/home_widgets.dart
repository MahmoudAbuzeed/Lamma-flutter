import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/router/routes.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../../discover/domain/discover.dart';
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
            Text('$count', style: LammaType.titleMd.copyWith(color: c.textPrimary)),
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

class CoinWalletChip extends StatelessWidget {
  const CoinWalletChip({required this.coins, super.key, this.chipKey});

  final int coins;
  final GlobalKey? chipKey;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      key: chipKey,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: ShapeDecoration(
        color: c.surface,
        shape: StadiumBorder(side: BorderSide(color: c.outline)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🪙', style: TextStyle(fontSize: 15)),
          const SizedBox(width: 4),
          CountUp(
            value: coins,
            style: LammaType.titleMd.copyWith(color: c.coinText),
            duration: Motion.slow,
          ),
        ],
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
                    Text(
                      '🏮 ${l10n.dailyTitle}',
                      style: LammaType.labelLg.copyWith(color: c.saffronText),
                    ),
                    const Spacer(),
                    if (daily != null)
                      Countdown(
                        until: daily!.resetsAt,
                        style: LammaType.labelMd.copyWith(color: c.textMuted),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  quiz?.title ?? (loading ? '…' : l10n.comingSoon),
                  style: LammaType.displaySm.copyWith(color: c.textPrimary),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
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

class MissionsStrip extends StatelessWidget {
  const MissionsStrip({required this.missions, super.key});

  final List<Mission> missions;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    if (missions.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
          child: Text(
            '🎯 ${l10n.missions}',
            style: LammaType.displaySm.copyWith(color: c.textPrimary),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 118,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter),
            itemCount: missions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, i) => StaggerIn(
              index: i,
              horizontal: true,
              child: MissionCard(mission: missions[i]),
            ),
          ),
        ),
      ],
    );
  }
}

class MissionCard extends StatelessWidget {
  const MissionCard({required this.mission, super.key});

  final Mission mission;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final done = mission.done;
    return SizedBox(
      width: 200,
      child: GlowCard(
        glow: done ? GlowLevel.soft : GlowLevel.none,
        accent: c.correct,
        padding: const EdgeInsets.all(12),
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

class CategoryTile extends StatelessWidget {
  const CategoryTile({required this.category, super.key, this.index = 0});

  final Category category;
  final int index;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final arabic = Localizations.localeOf(context).languageCode == 'ar';
    return StaggerIn(
      index: index,
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        onTap: () => context.push(Routes.category(category.id)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(category.icon ?? '🎲', style: const TextStyle(fontSize: 28)),
            const SizedBox(height: 6),
            Text(
              category.localized(arabic),
              style: LammaType.labelMd.copyWith(color: c.textPrimary),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// Small helper so rails can take either a feed slice or null while loading.
List<QuizCard>? sliceOrNull(AsyncValue<List<QuizCard>> v) => v.value;
