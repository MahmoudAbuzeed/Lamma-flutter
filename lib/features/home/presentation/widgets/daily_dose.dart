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
import '../../../play/data/play_difficulty_controller.dart';
import '../../../progress/domain/progress.dart';
import '../../../quiz/presentation/format_label.dart';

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

/// Room kept clear at the pane's end edge for Nour.
const double _mascotLane = 104;
const double _paneMinHeight = 188;
const PaneHue _hue = PaneHue.night;

/// The hero of Home, and its one lit pane: today's quiz, how long it lasts, and the way in.
/// Once played it shows the result and counts down to the next dose.
class DailyDoseHero extends ConsumerWidget {
  const DailyDoseHero({required this.daily, super.key, this.loading = false});

  final Daily? daily;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    final quiz = daily?.quiz;
    final played = daily?.isPlayed ?? false;
    final correct = (daily?.played?['correct'] as num?)?.toInt();
    final total = (daily?.played?['total'] as num?)?.toInt();
    void open() => context.push(Routes.quiz(quiz!.id, context: 'DAILY', modeId: daily?.modeId));
    final modeId = daily?.modeId;
    // The card opens the quiz page; its button starts the play, so one tap is enough.
    void play() => modeId == null
        ? open()
        : context.push(
            Routes.play(
              quiz!.id,
              modeId,
              context: 'DAILY',
              difficulty: ref.read(playDifficultyControllerProvider).wire,
            ),
          );
    final share = correct != null && total != null && total > 0 ? correct / total : null;
    final mood = switch (share) {
      _ when !played => MascotMood.happy,
      null => MascotMood.celebrate,
      0.0 => MascotMood.oops,
      < 0.5 => MascotMood.happy,
      _ => MascotMood.celebrate,
    };
    return _DosePane(
      mood: mood,
      onTap: quiz == null ? null : open,
      header: Row(
        children: [
          Expanded(
            child: Text(
              l10n.dailyTitle,
              style: LammaType.labelLg.copyWith(color: pane.onMuted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Up to two thirds of the row, no wider than it needs; its label shrinks first.
          if (daily != null)
            Flexible(
              flex: 2,
              child: _Capsule(icon: LammaIcons.hourglass, until: daily!.resetsAt),
            ),
        ],
      ),
      title: quiz?.title ?? (loading ? '…' : l10n.comingSoon),
      titleDirection: quiz == null ? null : AppLocale.directionFor(quiz.lang),
      children: [
        if (quiz != null && !played)
          Wrap(
            spacing: LammaSpace.md,
            runSpacing: LammaSpace.xs,
            children: [
              _Fact(icon: LammaIcons.question, text: quiz.questionsLabel(l10n)),
              _Fact(icon: LammaIcons.timer, text: l10n.minutesLong(quiz.minutes)),
            ],
          ),
        if (played)
          _Fact(
            icon: LammaIcons.checkCircle,
            iconColor: pane.glow,
            text: correct != null && total != null && total > 0
                ? l10n.scoreOf(correct, total)
                : l10n.dailyDone,
          ),
        if (quiz != null && !played) ...[
          const SizedBox(height: LammaSpace.lg),
          LammaButton(
            label: l10n.playCta,
            kind: LammaButtonKind.accent,
            size: LammaButtonSize.md,
            expand: false,
            icon: const Icon(LammaIcons.play),
            onPressed: play,
          ),
        ],
      ],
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
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    return _DosePane(
      mood: MascotMood.wow,
      onTap: onTap,
      header: Text(
        l10n.dailyTitle,
        style: LammaType.labelLg.copyWith(color: pane.onMuted),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      title: l10n.dailySealed,
      children: [_Fact(icon: LammaIcons.tap, text: l10n.dailyOpen)],
    );
  }
}

/// Shared frame of both faces, so the card keeps its size while it turns.
class _DosePane extends StatelessWidget {
  const _DosePane({
    required this.mood,
    required this.header,
    required this.title,
    required this.children,
    this.titleDirection,
    this.onTap,
  });

  final MascotMood mood;
  final Widget header;
  final String title;
  final TextDirection? titleDirection;
  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    return GlassPane(
      hue: _hue,
      hero: true,
      radius: LammaRadius.xl,
      padding: EdgeInsets.zero,
      glowAt: const AlignmentDirectional(0.74, 0.2),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: _paneMinHeight),
        child: Stack(
          children: [
            PositionedDirectional(
              end: LammaSpace.sm,
              bottom: LammaSpace.xs,
              child: Mascot(size: 92, mood: mood),
            ),
            Padding(
              padding: const EdgeInsets.all(LammaSpace.lg + LammaSpace.xs),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  const SizedBox(height: LammaSpace.sm),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: _mascotLane),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: double.infinity,
                          child: Text(
                            title,
                            textDirection: titleDirection,
                            style: LammaType.displayMd.copyWith(color: pane.on),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(height: LammaSpace.sm),
                        ...children,
                      ],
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
}

/// One fact about the dose: an icon and a few words.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text, this.iconColor});

  final IconData icon;
  final String text;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: LammaIconSize.sm, color: iconColor ?? pane.onMuted),
        const SizedBox(width: LammaSpace.xs),
        Flexible(
          child: Text(
            text,
            style: LammaType.labelLg.copyWith(color: pane.on),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

/// The reset countdown in a frosted capsule.
class _Capsule extends StatelessWidget {
  const _Capsule({required this.icon, required this.until});

  final IconData icon;
  final DateTime until;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    return DecoratedBox(
      decoration: ShapeDecoration(color: pane.onFaint, shape: const StadiumBorder()),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm + 2, vertical: LammaSpace.xs),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: LammaIconSize.xs, color: pane.onMuted),
            const SizedBox(width: LammaSpace.xs),
            // The label gives way first: the time is what matters.
            Flexible(
              child: Text(
                context.l10n.dailyNextIn,
                style: LammaType.labelSm.copyWith(color: pane.onMuted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: LammaSpace.xs),
            Countdown(
              until: until,
              style: LammaType.statSm.copyWith(color: pane.on),
            ),
          ],
        ),
      ),
    );
  }
}
