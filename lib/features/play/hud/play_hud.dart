import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// Countdown ring driven by one ticker; repaints only when the fraction moves.
/// Pulses, ticks and heartbeats in the last five seconds.
class TimerRing extends ConsumerStatefulWidget {
  const TimerRing({
    required this.deadline,
    required this.totalMs,
    required this.onExpired,
    super.key,
    this.size = 56,
    this.frozenAt,
  });

  final DateTime? deadline;
  final int totalMs;
  final VoidCallback onExpired;
  final double size;

  /// While set, time stands still at this instant (the reveal hold between questions).
  final DateTime? frozenAt;

  @override
  ConsumerState<TimerRing> createState() => _TimerRingState();
}

class _TimerRingState extends ConsumerState<TimerRing> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _fraction = ValueNotifier<double>(1);
  final _seconds = ValueNotifier<int>(0);
  bool _expired = false;
  int _lastTickSecond = -1;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void didUpdateWidget(TimerRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadline != widget.deadline) {
      _expired = false;
      _lastTickSecond = -1;
    }
  }

  void _tick(Duration _) {
    final deadline = widget.deadline;
    if (deadline == null) {
      if (_fraction.value != 1) _fraction.value = 1;
      return;
    }
    final remaining = deadline.difference(widget.frozenAt ?? DateTime.now()).inMilliseconds;
    final clamped = remaining.clamp(0, widget.totalMs);
    final f = widget.totalMs == 0 ? 0.0 : clamped / widget.totalMs;
    if ((f - _fraction.value).abs() >= 1 / 360) _fraction.value = f;
    final secs = (clamped / 1000).ceil();
    if (secs != _seconds.value) _seconds.value = secs;
    if (secs <= 5 && secs > 0 && secs != _lastTickSecond) {
      _lastTickSecond = secs;
      ref.read(sfxServiceProvider).play(Sfx.tick, volume: 0.6);
      ref.read(hapticsProvider).heartbeat();
    }
    if (remaining <= 0 && !_expired) {
      _expired = true;
      ref.read(sfxServiceProvider).play(Sfx.timerEnd);
      ref.read(hapticsProvider).heavy();
      widget.onExpired();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fraction.dispose();
    _seconds.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final reduced = !context.motion.decor;
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: ValueListenableBuilder<int>(
          valueListenable: _seconds,
          builder: (context, secs, _) {
            final danger = secs <= 5 && widget.deadline != null;
            return AnimatedScale(
              scale: danger && !reduced ? 1.06 : 1,
              duration: const Duration(milliseconds: 500),
              child: CustomPaint(
                painter: _RingPainter(
                  fraction: _fraction,
                  track: c.outline,
                  colorFor: (f) => c.timerFor(f, lastSeconds: danger),
                ),
                child: Center(
                  child: Text(
                    widget.deadline == null ? '∞' : '$secs',
                    style: LammaType.numberTimer.copyWith(
                      fontSize: widget.size * 0.36,
                      color: danger ? c.timerDanger : c.textPrimary,
                    ),
                    textDirection: TextDirection.ltr,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.fraction, required this.track, required this.colorFor})
    : super(repaint: fraction);

  final ValueNotifier<double> fraction;
  final Color track;
  final Color Function(double) colorFor;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.1;
    final rect = Rect.fromLTWH(stroke / 2, stroke / 2, size.width - stroke, size.height - stroke);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final f = fraction.value;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      -math.pi * 2 * f,
      false,
      Paint()
        ..color = colorFor(f)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.track != track;
}

class ProgressPill extends StatelessWidget {
  const ProgressPill({required this.done, required this.total, super.key});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RepaintBoundary(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$done / $total',
            style: LammaType.labelLg.copyWith(color: c.textSecondary),
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: LammaSpace.xs),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: total == 0 ? 0 : done / total),
              duration: Motion.base,
              curve: Motion.emphasized,
              builder: (context, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 6,
                color: c.saffron,
                backgroundColor: c.outline,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Flame that grows with the streak and bursts at 3, 5 and 10.
class StreakFlame extends StatelessWidget {
  const StreakFlame({required this.streak, super.key});

  final int streak;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final milestone = streak == 3 || streak == 5 || streak == 10;
    final lit = streak >= 3;
    return RepaintBoundary(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopIn(
            key: ValueKey(milestone ? streak : -1),
            child: LammaEmoji(lit ? '🐈' : '✨', size: lit ? 24.0 + math.min(streak, 10) : 20),
          ),
          const SizedBox(width: 2),
          Text(
            '$streak',
            style: LammaType.titleLg.copyWith(color: lit ? c.flameText : c.textSecondary),
            textDirection: TextDirection.ltr,
          ),
        ],
      ),
    );
  }
}

class LivesHearts extends StatelessWidget {
  const LivesHearts({required this.lives, required this.max, super.key});

  final int lives;
  final int max;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < max; i++)
          AnimatedScale(
            scale: i < lives ? 1 : 0.7,
            duration: Motion.bouncy,
            curve: Motion.back,
            child: AnimatedOpacity(
              opacity: i < lives ? 1 : 0.3,
              duration: Motion.base,
              child: const LammaEmoji('❤️', size: LammaIconSize.md),
            ),
          ),
      ],
    );
  }
}

class ScorePill extends StatelessWidget {
  const ScorePill({required this.score, super.key});

  final int score;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return RepaintBoundary(
      child: CountUp(
        value: score,
        style: LammaType.displaySm.copyWith(color: c.saffronText),
        duration: Motion.slow,
      ),
    );
  }
}

/// Reveals the hint after the mode's delay.
class HintPill extends StatefulWidget {
  const HintPill({
    required this.hint,
    required this.revealed,
    required this.onReveal,
    super.key,
    this.delay = Duration.zero,
  });

  final String hint;
  final bool revealed;
  final VoidCallback onReveal;
  final Duration delay;

  @override
  State<HintPill> createState() => _HintPillState();
}

class _HintPillState extends State<HintPill> {
  late final DateTime _availableAt = DateTime.now().add(widget.delay);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final ready = DateTime.now().isAfter(_availableAt);
    return AnimatedSize(
      duration: Motion.base,
      curve: Motion.emphasized,
      alignment: AlignmentDirectional.centerStart,
      child: widget.revealed
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: ShapeDecoration(
                color: c.saffron.withValues(alpha: 0.15),
                shape: const StadiumBorder(),
              ),
              child: EmojiText(
                '💡 ${widget.hint}',
                style: LammaType.labelMd.copyWith(color: c.saffronText),
              ),
            )
          : TextButton.icon(
              onPressed: ready ? widget.onReveal : null,
              icon: const LammaEmoji('💡', size: LammaIconSize.md),
              label: Text(
                ready ? '' : '${_availableAt.difference(DateTime.now()).inSeconds + 1}s',
                style: LammaType.labelSm,
              ),
            ),
    );
  }
}

/// Bet sheet for wager modes: returns the chosen points.
Future<int?> showWagerSheet(
  BuildContext context, {
  required int min,
  required int max,
  required int score,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    builder: (ctx) => _WagerSheet(min: min, max: max, score: score),
  );
}

class _WagerSheet extends StatelessWidget {
  const _WagerSheet({required this.min, required this.max, required this.score});

  final int min;
  final int max;
  final int score;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, LammaSpace.sm, 20, 20),
      child: WagerPicker(
        min: min,
        max: max,
        score: score,
        onConfirm: (v) => Navigator.pop(context, v),
      ),
    ),
  );
}

/// The bet slider: coins grow with the stake, the confirm button locks it.
class WagerPicker extends StatefulWidget {
  const WagerPicker({
    required this.min,
    required this.max,
    required this.score,
    required this.onConfirm,
    super.key,
    this.confirmLabel,
    this.initial,
  });

  final int min;
  final int max;
  final int score;
  final ValueChanged<int> onConfirm;
  final String? confirmLabel;
  final int? initial;

  @override
  State<WagerPicker> createState() => _WagerPickerState();
}

class _WagerPickerState extends State<WagerPicker> {
  late double _value = (widget.initial ?? widget.min).toDouble();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final hi = math.max(widget.max, widget.min);
    final coins = (1 + (hi == widget.min ? 0 : (_value - widget.min) / (hi - widget.min) * 5))
        .round();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const LammaEmoji('🎰', size: 44),
        const SizedBox(height: 6),
        Text(
          '${_value.round()}',
          style: LammaType.numberScore.copyWith(fontSize: 44, color: c.coinText),
          textDirection: TextDirection.ltr,
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [for (var i = 0; i < coins; i++) const LammaEmoji('🪙', size: 22)],
        ),
        Slider(
          value: _value.clamp(widget.min.toDouble(), hi.toDouble()),
          min: widget.min.toDouble(),
          max: hi.toDouble(),
          divisions: hi > widget.min ? math.min(hi - widget.min, 50) : null,
          activeColor: c.coin,
          onChanged: hi > widget.min ? (v) => setState(() => _value = v) : null,
        ),
        Row(
          children: [
            Text(
              '${widget.min}',
              style: LammaType.labelMd.copyWith(color: c.textMuted),
              textDirection: TextDirection.ltr,
            ),
            const Spacer(),
            Text(
              '$hi',
              style: LammaType.labelMd.copyWith(color: c.textMuted),
              textDirection: TextDirection.ltr,
            ),
          ],
        ),
        const SizedBox(height: LammaSpace.sm),
        if (widget.confirmLabel == null)
          Tooltip(
            message: context.l10n.lockBet,
            child: FilledButton(
              onPressed: () => widget.onConfirm(_value.round()),
              child: Icon(LammaIcons.lock, semanticLabel: context.l10n.lockBet),
            ),
          )
        else
          LammaButton(
            label: widget.confirmLabel!,
            icon: const Icon(LammaIcons.lock),
            onPressed: () => widget.onConfirm(_value.round()),
          ),
      ],
    );
  }
}
