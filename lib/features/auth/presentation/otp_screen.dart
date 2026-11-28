import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/audio/sfx_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';
import 'widgets/auth_stage.dart';

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({required this.email, super.key, this.guestUpgrade = false});

  final String email;

  /// The code confirms a guest's email sign-up: the guest's own session
  /// answers for it, and the account that comes back is the same one.
  final bool guestUpgrade;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> with AuthStageReactions<OtpScreen> {
  final _otp = GlobalKey<OtpFieldState>();
  final _shake = ShakeController();
  static const _resendWait = 30;

  bool _busy = false;
  bool _greeted = false;
  int _resendIn = _resendWait;
  Timer? _countdown;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_greeted) return;
    _greeted = true;
    say(context.l10n.nourCode, mood: MascotMood.thinking);
  }

  @override
  void dispose() {
    _countdown?.cancel();
    _shake.dispose();
    super.dispose();
  }

  /// Counts the wait before another code can be asked for, then stops.
  void _startCountdown() {
    _countdown?.cancel();
    _resendIn = _resendWait;
    _countdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendIn <= 1) timer.cancel();
      setState(() => _resendIn--);
    });
  }

  Future<void> _verify(String code) async {
    final l10n = context.l10n;
    setState(() => _busy = true);
    say(l10n.nourChecking, mood: MascotMood.thinking);
    try {
      final auth = ref.read(authControllerProvider.notifier);
      if (widget.guestUpgrade) {
        await auth.confirmGuestUpgrade(code);
      } else {
        await auth.verifyOtp(email: widget.email, otp: code);
      }
      if (mounted) stageCelebrate(l10n.nourLetsGo);
    } catch (e) {
      ref.read(hapticsProvider).wrong();
      _shake.shake();
      _otp.currentState?.clear();
      if (mounted) {
        doodles.startle();
        say(l10n.nourOops, mood: MascotMood.oops);
        showError(context, e);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      final auth = ref.read(authControllerProvider.notifier);
      if (widget.guestUpgrade) {
        await auth.resendGuestUpgrade();
      } else {
        await auth.resendOtp(widget.email);
      }
      if (mounted) {
        play(Sfx.notify, volume: 0.5);
        say(context.l10n.nourCode, mood: MascotMood.cheer, hop: true);
        showToast(context, context.l10n.otpResent);
        setState(_startCountdown);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return AuthStage(
      buddy: buddy,
      cardShake: cardShake,
      doodles: doodles,
      jokes: jokes,
      onBuddyTap: onBuddyTap,
      children: [
        AuthCardTitle(title: l10n.otpTitle, subtitle: l10n.otpBody(widget.email)),
        const SizedBox(height: LammaSpace.xl),
        OtpField(key: _otp, shake: _shake, onCompleted: _busy ? (_) {} : _verify),
        const SizedBox(height: LammaSpace.lg),
        SizedBox(
          height: 40,
          child: Center(child: _busy ? const CircularProgressIndicator() : null),
        ),
        TextButton(
          onPressed: _resendIn == 0 ? _resend : null,
          child: Text(
            _resendIn == 0 ? l10n.otpResend : '${l10n.otpResend} ($_resendIn)',
            style: LammaType.labelLg.copyWith(color: _resendIn == 0 ? c.saffronText : c.textMuted),
          ),
        ),
      ],
    );
  }
}
