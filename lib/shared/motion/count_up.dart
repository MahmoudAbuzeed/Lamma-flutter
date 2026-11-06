import 'package:flutter/material.dart';

import 'motion_scale.dart';
import 'motion_tokens.dart';

/// Rolls an integer from its previous value to [value]. Digits sit in
/// fixed-width slots so the layout never jitters while counting.
class CountUp extends StatelessWidget {
  const CountUp({
    required this.value,
    required this.style,
    super.key,
    this.duration = Motion.reveal,
    this.curve = Motion.expo,
    this.format,
    this.from,
  });

  final int value;
  final TextStyle style;
  final Duration duration;
  final Curve curve;
  final String Function(int value)? format;

  /// Start value for the first build (defaults to 0).
  final int? from;

  @override
  Widget build(BuildContext context) {
    final animate = context.motion.structure;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: (from ?? 0).toDouble(), end: value.toDouble()),
      duration: animate ? duration : Duration.zero,
      curve: curve,
      builder: (context, v, _) =>
          FixedDigits(text: (format ?? (n) => '$n')(v.round()), style: style),
    );
  }
}

/// Lays each digit in a slot as wide as the widest digit of [style].
class FixedDigits extends StatelessWidget {
  const FixedDigits({required this.text, required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final dir = Directionality.of(context);
    final painter = TextPainter(
      text: TextSpan(text: '8', style: style),
      textDirection: dir,
      // Same scale the digits render at, or each slot is narrower than its digit.
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final slot = painter.width;
    painter.dispose();
    return Row(
      mainAxisSize: MainAxisSize.min,
      textDirection: TextDirection.ltr,
      children: [
        for (final ch in text.characters)
          if (_isDigit(ch))
            SizedBox(
              width: slot,
              child: Text(ch, style: style, textAlign: TextAlign.center),
            )
          else
            Text(ch, style: style),
      ],
    );
  }

  static bool _isDigit(String ch) {
    final c = ch.codeUnitAt(0);
    return (c >= 0x30 && c <= 0x39) || (c >= 0x660 && c <= 0x669);
  }
}
