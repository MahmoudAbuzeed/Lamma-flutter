import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/l10n/l10n.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

/// The milestone a streak just crossed (10, 5 or 3), or null.
int? streakMilestone(int prev, int next) {
  for (final m in const [10, 5, 3]) {
    if (prev < m && next >= m) return m;
  }
  return null;
}

/// "🔥 ×3 On fire!" slides in under the status bar for a beat and leaves.
abstract final class StreakBanner {
  static void show(BuildContext context, {required int streak}) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    // Read everything from the caller now: the entry rebuilds after the answered page, and
    // with it this context, may have left the tree.
    final c = context.colors;
    final text = context.l10n.streakCount(streak);
    final animate = context.motion.structure;
    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Banner(
        streak: streak,
        text: text,
        colors: c,
        animate: animate,
        onDone: () => entry.remove(),
      ),
    );
    overlay.insert(entry);
  }
}

class _Banner extends StatefulWidget {
  const _Banner({
    required this.streak,
    required this.text,
    required this.colors,
    required this.animate,
    required this.onDone,
  });

  final int streak;
  final String text;
  final LammaColors colors;
  final bool animate;
  final VoidCallback onDone;

  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: Motion.celebrate,
  );
  late final Animation<Offset> _slide = _ctrl.drive(
    TweenSequence<Offset>([
      TweenSequenceItem(
        tween: Tween(
          begin: const Offset(0, -1.4),
          end: Offset.zero,
        ).chain(CurveTween(curve: Motion.emphasized)),
        weight: 25,
      ),
      TweenSequenceItem(tween: ConstantTween(Offset.zero), weight: 50),
      TweenSequenceItem(
        tween: Tween(
          begin: Offset.zero,
          end: const Offset(0, -1.4),
        ).chain(CurveTween(curve: Motion.exit)),
        weight: 25,
      ),
    ]),
  );
  Timer? _static;

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _ctrl.forward().whenComplete(widget.onDone);
    } else {
      _static = Timer(Motion.celebrate, widget.onDone);
    }
  }

  @override
  void dispose() {
    _static?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.colors;
    final card = Center(
      child: GlowCard(
        glow: GlowLevel.none,
        accent: c.flameStart,
        padding: const EdgeInsets.symmetric(horizontal: LammaSpace.lg, vertical: 10),
        radius: LammaRadius.md,
        borderSide: BorderSide(color: c.flameStart, width: 1.5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            EmojiText(
              '🔥 ×${widget.streak}',
              style: LammaType.titleLg.copyWith(color: c.flameText),
              textDirection: TextDirection.ltr,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                widget.text,
                style: LammaType.titleMd.copyWith(color: c.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
    return Positioned(
      top: MediaQuery.paddingOf(context).top + 8,
      left: LammaSpace.gutter,
      right: LammaSpace.gutter,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: widget.animate ? SlideTransition(position: _slide, child: card) : card,
        ),
      ),
    );
  }
}
