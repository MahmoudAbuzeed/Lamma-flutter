import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/errors/error_presenter.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/providers/core_providers.dart';
import '../../../core/theme/theme.dart';
import '../../../shared/audio/haptics_service.dart';
import '../../../shared/motion/motion.dart';
import '../../../shared/widgets/widgets.dart';

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({required this.email, super.key});

  final String email;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _otp = GlobalKey<OtpFieldState>();
  final _shake = ShakeController();
  bool _busy = false;
  int _resendIn = 30;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  void _tick() {
    Future<void>.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      if (_resendIn > 0) setState(() => _resendIn--);
      _tick();
    });
  }

  Future<void> _verify(String code) async {
    setState(() => _busy = true);
    try {
      await ref.read(authControllerProvider.notifier).verifyOtp(email: widget.email, otp: code);
      ref.read(hapticsProvider).correct();
    } catch (e) {
      ref.read(hapticsProvider).wrong();
      _shake.shake();
      _otp.currentState?.clear();
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    try {
      await ref.read(authControllerProvider.notifier).resendOtp(widget.email);
      if (mounted) {
        showToast(context, context.l10n.otpResent);
        setState(() => _resendIn = 30);
      }
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final c = context.colors;
    return LammaScaffold(
      appBar: const LammaAppBar(),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LammaSpace.xl),
          child: Column(
            children: [
              const Hero(
                tag: 'mascot',
                child: Mascot(size: 100, mood: MascotMood.thinking),
              ),
              const SizedBox(height: LammaSpace.lg),
              Text(l10n.otpTitle, style: LammaType.displayLg.copyWith(color: c.textPrimary)),
              const SizedBox(height: LammaSpace.sm),
              Text(
                l10n.otpBody(widget.email),
                style: LammaType.bodyMd.copyWith(color: c.textSecondary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: LammaSpace.xl),
              OtpField(key: _otp, shake: _shake, onCompleted: _busy ? (_) {} : _verify),
              const SizedBox(height: LammaSpace.xl),
              if (_busy) const CircularProgressIndicator(),
              const Spacer(),
              TextButton(
                onPressed: _resendIn == 0 ? _resend : null,
                child: Text(
                  _resendIn == 0 ? l10n.otpResend : '${l10n.otpResend} ($_resendIn)',
                  style: LammaType.labelLg.copyWith(
                    color: _resendIn == 0 ? c.saffronText : c.textMuted,
                  ),
                ),
              ),
              const SizedBox(height: LammaSpace.lg),
            ],
          ),
        ),
      ),
    );
  }
}
