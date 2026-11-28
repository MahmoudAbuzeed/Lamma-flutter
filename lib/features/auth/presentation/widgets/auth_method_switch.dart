import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../../core/l10n/l10n.dart';
import '../../../../core/theme/theme.dart';
import '../../../../shared/motion/motion.dart';

/// Phone sign-in has no server side yet: the chip shows, says "Soon", and never selects.
const phoneAuthReady = false;

/// How the player signs in: email (the one that works) or a phone number (soon).
class AuthMethodSwitch extends StatefulWidget {
  const AuthMethodSwitch({required this.onPhoneTap, super.key});

  /// A tap on the phone chip while phone sign-in is not ready.
  final VoidCallback onPhoneTap;

  @override
  State<AuthMethodSwitch> createState() => _AuthMethodSwitchState();
}

class _AuthMethodSwitchState extends State<AuthMethodSwitch> {
  final _shake = ShakeController();

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _phone() {
    _shake.shake();
    widget.onPhoneTap();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      children: [
        Expanded(
          child: _MethodChip(icon: LammaIcons.mail, label: l10n.authMethodEmail, selected: true),
        ),
        const SizedBox(width: LammaSpace.sm),
        Expanded(
          child: Shake(
            controller: _shake,
            amplitude: 8,
            child: Semantics(
              button: true,
              enabled: phoneAuthReady,
              label: l10n.authPhoneSoonLabel,
              excludeSemantics: true,
              onTap: _phone,
              child: Squishy(
                onTap: _phone,
                pressedScale: 0.94,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _MethodChip(
                      icon: LammaIcons.phone,
                      label: l10n.authMethodPhone,
                      selected: false,
                      muted: true,
                    ),
                    PositionedDirectional(top: -10, end: -4, child: _SoonSticker(l10n.comingSoon)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.icon,
    required this.label,
    required this.selected,
    this.muted = false,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final fg = selected ? c.saffronText : (muted ? c.textMuted : c.textSecondary);
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.md),
      decoration: BoxDecoration(
        color: selected ? c.saffron.withValues(alpha: 0.1) : c.canvas,
        borderRadius: BorderRadius.circular(LammaRadius.md + context.feel.radiusBoost),
        border: Border.all(color: selected ? c.saffron : c.hairline, width: selected ? 1.5 : 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: LammaIconSize.sm, color: fg),
          const SizedBox(width: LammaSpace.xs + 2),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: LammaType.labelLg.copyWith(color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tilted "Soon" sticker that wobbles on a slow loop.
class _SoonSticker extends StatelessWidget {
  const _SoonSticker(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final sticker = Container(
      padding: const EdgeInsets.symmetric(horizontal: LammaSpace.sm, vertical: 2),
      decoration: BoxDecoration(
        color: c.coin,
        borderRadius: BorderRadius.circular(LammaRadius.pill),
        boxShadow: [BoxShadow(color: c.shadow, blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Text(
        label,
        style: LammaType.labelSm.copyWith(color: LammaPanes.ink, fontWeight: FontWeight.w700),
      ),
    );
    if (!context.motion.decor) return Transform.rotate(angle: 0.12, child: sticker);
    return sticker
        .animate(onPlay: (ctrl) => ctrl.repeat(reverse: true))
        .rotate(begin: 0.012, end: 0.03, duration: 900.ms, curve: Curves.easeInOutSine)
        .scaleXY(begin: 1, end: 1.06, duration: 900.ms, curve: Curves.easeInOutSine);
  }
}
