import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// The colour a player's finds have on the board, by their seat. Solid on white and on a photo.
Color seatColor(BuildContext context, int seat) =>
    context.pane(_seatHues[seat < 0 ? 0 : seat % _seatHues.length]).top;

const List<PaneHue> _seatHues = [
  PaneHue.teal,
  PaneHue.rose,
  PaneHue.amber,
  PaneHue.indigo,
  PaneHue.emerald,
  PaneHue.ruby,
  PaneHue.sapphire,
  PaneHue.amethyst,
];

/// After a wrong tap the board is under ice until [until]: it takes no taps and counts down.
class FreezeVeil extends StatefulWidget {
  const FreezeVeil({required this.until, required this.child, super.key});

  final DateTime? until;
  final Widget child;

  @override
  State<FreezeVeil> createState() => _FreezeVeilState();
}

class _FreezeVeilState extends State<FreezeVeil> {
  Timer? _tick;
  int _left = 0;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(FreezeVeil old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _read();
  }

  void _read() {
    _tick?.cancel();
    final ms = widget.until?.difference(DateTime.now()).inMilliseconds ?? 0;
    _left = ms <= 0 ? 0 : (ms / 1000).ceil();
    if (ms > 0) {
      // To the next whole second, so the number never jumps.
      _tick = Timer(Duration(milliseconds: ms - (_left - 1) * 1000 + 1), () {
        if (mounted) setState(_read);
      });
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final frozen = _left > 0;
    final ice = context.pane(PaneHue.sapphire);
    return Stack(
      fit: StackFit.passthrough,
      children: [
        IgnorePointer(ignoring: frozen, child: widget.child),
        if (frozen)
          Positioned.fill(
            child: Semantics(
              liveRegion: true,
              label: '$_left',
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: ice.bottom.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(LammaRadius.lg),
                ),
                child: Center(
                  child: PopIn(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const LammaEmoji('🧊', size: 72),
                        const SizedBox(height: LammaSpace.xs),
                        Text(
                          '$_left',
                          style: LammaType.displayMd.copyWith(color: ice.on),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// One line over the board: what to do now, or what just happened.
class BoardLine extends StatelessWidget {
  const BoardLine({required this.text, super.key, this.leading, this.strong = false});

  final String text;
  final Widget? leading;

  /// It is about this player: their turn, their find.
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.gutter, vertical: LammaSpace.sm),
      child: AnimatedSwitcher(
        duration: context.motion.structure ? Motion.snappy : Duration.zero,
        child: Row(
          key: ValueKey(text),
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: LammaSpace.sm)],
            Flexible(
              child: Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: LammaType.titleLg.copyWith(color: strong ? c.saffronText : c.textPrimary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
