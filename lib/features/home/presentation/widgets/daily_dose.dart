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
import '../../../play/data/answer_way_controller.dart';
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

const PaneHue _hue = PaneHue.night;

/// The hero of Home, and its one lit pane: today's quiz, how long it lasts, and the way in.
/// Once played there is nothing left to do in it, so it gives the room back: a slim row with
/// the result and the time to the next dose.
class DailyDoseHero extends ConsumerWidget {
  const DailyDoseHero({required this.daily, super.key, this.loading = false});

  final Daily? daily;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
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
              answers: ref.read(answerWayControllerProvider).name,
            ),
          );
    final share = correct != null && total != null && total > 0 ? correct / total : null;
    final Widget face = played
        ? _DoseDone(
            key: const ValueKey('dose-done'),
            mood: switch (share) {
              null => MascotMood.celebrate,
              0.0 => MascotMood.oops,
              < 0.5 => MascotMood.happy,
              _ => MascotMood.celebrate,
            },
            result: share == null ? null : l10n.scoreOf(correct!, total!),
            until: daily!.resetsAt,
            onTap: quiz == null ? null : open,
          )
        : _pane(context, open: open, play: play);
    if (!context.motion.structure) return face;
    // Home is under the play screen while the dose is played, and hears of it as the player
    // comes back: the pane folds down to its row and the page rises, where a swap would
    // make everything under it jump.
    return AnimatedSwitcher(
      duration: Motion.base,
      layoutBuilder: (current, leaving) => Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          // The face on its way out takes no room, or it would hold the height: it lies
          // over the top at its own size and the fold cuts it off as it fades.
          for (final old in leaving)
            Positioned.fill(
              child: IgnorePointer(
                child: ClipRect(
                  clipper: const _AboveFold(),
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: 0,
                    maxHeight: double.infinity,
                    child: old,
                  ),
                ),
              ),
            ),
          AnimatedSize(
            key: const ValueKey('dose-fold'),
            duration: Motion.enter,
            curve: Motion.standard,
            alignment: Alignment.topCenter,
            child: current,
          ),
        ],
      ),
      child: face,
    );
  }

  Widget _pane(BuildContext context, {required VoidCallback open, required VoidCallback play}) {
    final l10n = context.l10n;
    final pane = context.pane(_hue);
    final quiz = daily?.quiz;
    return HeroPane(
      key: const ValueKey('dose-pane'),
      hue: _hue,
      mood: MascotMood.happy,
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
              child: _Capsule(
                icon: LammaIcons.hourglass,
                // Until it is played the clock is the time left for today's dose.
                label: l10n.dailyEndsIn,
                until: daily!.resetsAt,
              ),
            ),
        ],
      ),
      title: quiz?.title ?? (loading ? '…' : l10n.comingSoon),
      titleDirection: quiz == null ? null : AppLocale.directionFor(quiz.lang),
      children: [
        if (quiz != null) ...[
          Wrap(
            spacing: LammaSpace.md,
            runSpacing: LammaSpace.xs,
            children: [
              _Fact(icon: LammaIcons.question, text: quiz.questionsLabel(l10n)),
              _Fact(icon: LammaIcons.timer, text: l10n.minutesLong(quiz.minutes)),
            ],
          ),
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

/// Cuts off what is below the bottom edge and nothing else, so a glow to the sides stays whole.
class _AboveFold extends CustomClipper<Rect> {
  const _AboveFold();

  @override
  Rect getClip(Size size) => Rect.fromLTRB(-size.width, -size.height, size.width * 2, size.height);

  @override
  bool shouldReclip(_AboveFold oldClipper) => false;
}

/// Today's dose once it is played, on paper: how it went and when the next one comes.
class _DoseDone extends StatelessWidget {
  const _DoseDone({required this.mood, required this.until, super.key, this.result, this.onTap});

  final MascotMood mood;

  /// «4 of 6 correct»; null when the server kept no count.
  final String? result;
  final DateTime until;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final l10n = context.l10n;
    return GlowCard(
      onTap: onTap,
      padding: const EdgeInsetsDirectional.fromSTEB(
        LammaSpace.sm,
        LammaSpace.sm,
        LammaSpace.lg,
        LammaSpace.sm,
      ),
      child: Row(
        children: [
          Mascot(size: 44, mood: mood, animate: false),
          const SizedBox(width: LammaSpace.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(LammaIcons.checkCircle, size: LammaIconSize.sm, color: c.correct),
                    const SizedBox(width: LammaSpace.xs),
                    Flexible(
                      child: Text(
                        l10n.dailyDone,
                        style: LammaType.titleMd.copyWith(color: c.textPrimary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (result != null)
                  Text(
                    result!,
                    style: LammaType.labelMd.copyWith(color: c.textSecondary),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          const SizedBox(width: LammaSpace.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                l10n.dailyNextIn,
                style: LammaType.labelSm.copyWith(color: c.textMuted),
                maxLines: 1,
              ),
              Countdown(
                until: until,
                style: LammaType.statMd.copyWith(color: c.textPrimary),
              ),
            ],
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

  /// The hero leaves the flip card once the dose is played. Keyed, it is moved rather than
  /// built anew, so it can fold down to its played row from the size it had.
  final _hero = GlobalKey();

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
    final hero = DailyDoseHero(key: _hero, daily: widget.daily, loading: widget.loading);
    // The played row is a different size from the sealed face: it is not turned to.
    if (!_everSealed || (widget.daily?.isPlayed ?? false)) return hero;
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
    return HeroPane(
      hue: _hue,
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

/// One fact about the dose: an icon and a few words.
class _Fact extends StatelessWidget {
  const _Fact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final pane = context.pane(_hue);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: LammaIconSize.sm, color: pane.onMuted),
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
  const _Capsule({required this.icon, required this.label, required this.until});

  final IconData icon;
  final String label;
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
                label,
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
