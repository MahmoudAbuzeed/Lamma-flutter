import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/theme.dart';
import '../motion/motion.dart';

/// Stars for a finished play: half the items right earns one, three quarters two, all three.
int starsFor(int correct, int total) {
  if (total <= 0 || correct <= 0) return 0;
  if (correct >= total) return 3;
  final pct = correct / total;
  if (pct >= 0.75) return 2;
  if (pct >= 0.5) return 1;
  return 0;
}

/// Three star slots; the earned ones pop in one after another. [onStar] fires as each lands
/// so the caller can play a cue.
class StarRating extends StatefulWidget {
  const StarRating({
    required this.stars,
    super.key,
    this.size = 36,
    this.step = const Duration(milliseconds: 250),
    this.onStar,
  });

  final int stars;
  final double size;
  final Duration step;
  final void Function(int index)? onStar;

  @override
  State<StarRating> createState() => _StarRatingState();
}

class _StarRatingState extends State<StarRating> {
  final List<Timer> _timers = [];
  static const _lead = Duration(milliseconds: 300);

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(StarRating oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.stars != widget.stars) {
      _cancel();
      _schedule();
    }
  }

  void _schedule() {
    final onStar = widget.onStar;
    if (onStar == null) return;
    for (var i = 0; i < widget.stars.clamp(0, 3); i++) {
      _timers.add(Timer(_lead + widget.step * i, () => onStar(i)));
    }
  }

  void _cancel() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  @override
  void dispose() {
    _cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final earned = widget.stars.clamp(0, 3);
    // Fills from the reading start, like a progress bar: from the right in Arabic.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: i < earned
                ? PopIn(
                    delay: _lead + widget.step * i,
                    child: Icon(LammaIcons.starFilled, size: widget.size, color: c.coin),
                  )
                : Icon(LammaIcons.star, size: widget.size, color: c.outlineStrong),
          ),
      ],
    );
  }
}
