import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';
import '../../../../shared/widgets/widgets.dart';
import '../../domain/auth_validators.dart';

/// The new-password rule as three pills that tick as each part is met, over a bar that fills.
/// Only ever encouraging while typing: an unmet part stays neutral, never red; the form's own
/// message says what is missing after a submit.
class PasswordMeter extends StatefulWidget {
  const PasswordMeter({required this.controller, super.key, this.onStrong});

  final TextEditingController controller;

  /// Runs once each time the password goes from not meeting the rule to meeting all of it.
  final VoidCallback? onStrong;

  @override
  State<PasswordMeter> createState() => _PasswordMeterState();
}

class _PasswordMeterState extends State<PasswordMeter> {
  late var _rules = passwordRules(widget.controller.text);

  bool get _all => _rules.length && _rules.letter && _rules.digit;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onText);
  }

  @override
  void didUpdateWidget(PasswordMeter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onText);
      widget.controller.addListener(_onText);
      _rules = passwordRules(widget.controller.text);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onText);
    super.dispose();
  }

  void _onText() {
    final next = passwordRules(widget.controller.text);
    if (next == _rules) return;
    final wasAll = _all;
    setState(() => _rules = next);
    if (!wasAll && _all) widget.onStrong?.call();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    final met = [_rules.length, _rules.letter, _rules.digit].where((m) => m).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LammaProgressBar(value: met / 3, height: 6, color: _all ? c.correct : c.saffron),
        const SizedBox(height: LammaSpace.sm),
        Wrap(
          spacing: LammaSpace.xs + 2,
          runSpacing: LammaSpace.xs + 2,
          children: [
            _RulePill(label: l10n.pwRuleLength, met: _rules.length),
            _RulePill(label: l10n.pwRuleLetter, met: _rules.letter),
            _RulePill(label: l10n.pwRuleDigit, met: _rules.digit),
          ],
        ),
      ],
    );
  }
}

class _RulePill extends StatelessWidget {
  const _RulePill({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final motion = context.motion;
    final mark = met
        ? Icon(LammaIcons.checkCircle, key: const ValueKey(true), size: 16, color: c.correct)
        : Icon(LammaIcons.dot, key: const ValueKey(false), size: 16, color: c.textMuted);
    final pill = AnimatedContainer(
      duration: motion.structure ? Motion.base : Duration.zero,
      curve: Motion.standard,
      padding: const EdgeInsetsDirectional.fromSTEB(6, 4, 10, 4),
      decoration: BoxDecoration(
        color: met ? c.correctSoft : c.canvas,
        borderRadius: BorderRadius.circular(LammaRadius.pill),
        border: Border.all(color: met ? c.correct.withValues(alpha: 0.5) : c.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: motion.decor ? Motion.bouncy : Duration.zero,
            switchInCurve: Motion.overshoot,
            transitionBuilder: (child, a) => ScaleTransition(scale: a, child: child),
            child: mark,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: LammaType.labelMd.copyWith(color: met ? c.textPrimary : c.textSecondary),
          ),
        ],
      ),
    );
    if (!met || !motion.decor) return pill;
    // A little jump the moment a part is met.
    return pill
        .animate(key: ValueKey(label))
        .scaleXY(begin: 0.9, end: 1, duration: Motion.bouncy, curve: Motion.overshoot);
  }
}
